extends SceneTree

# PLANT --plant-sagging-winch -> [60 Hz the loaded winch and jib rise together above the roof]
# PLANT --plant-rigid-deck -> [60 Hz the breaking blow pitches the deck and drops the shoe while the sweep continues]
# PLANT --plant-dead-stacks -> [60 Hz the pressure climbs the chimneys before the annulus commits and vents on that tick]
# PLANT --plant-flat-bank -> [the outer arc follows the rising bank and flattens on return]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Boom := preload("res://src/boss/crane_boom.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_foundry_test")
var _game
var _boss
var _dt := 0.0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.spawner = _game.combat
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.FORWARD * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	await _ring_fit()
	var motion := MotionPrefs.reduced_motion
	var guard := FlashGuard.on
	for hz in [60, 90, 120]:
		_dt = 1.0 / hz
		MotionPrefs.reduced_motion = hz == 90
		FlashGuard.on = hz == 120
		if hz != 60:
			_boss.enter_arena(Vector3.FORWARD * 18.0)
		Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)
		await _break_crane(hz)
		_furnace(hz)
		_boss.exit_arena()
	MotionPrefs.reduced_motion = motion
	FlashGuard.on = guard
	_game.queue_free()
	await process_frame
	await physics_frame
	quit(_t.verdict())


func _ring_fit() -> void:
	var ship = _boss.ship
	var arena = _boss.arena
	var start: Vector3 = ship.global_position
	for i in 6:
		await process_frame
	var ring := ship.hull.get_node_or_null("WardenRing") as Node3D
	if not _t.check("the hull carries a posture ring", ring != null):
		return
	var arc := ring.get_node("Arc0") as MeshInstance3D
	var original := arc.mesh
	for i in 16:
		ship.move_to(arena.point_at(0.0, 16.0 + 0.08 * i), ship.heading)
		await process_frame
	_t.check("the flat floor ring follows the ship without remeshing", original != null and arc.mesh == original
		and Vector2(ring.global_position.x, ring.global_position.z).distance_to(Vector2(ship.global_position.x, ship.global_position.z)) < 0.1)
	ship.move_to(arena.point_at(0.0, 41.0), ship.heading)
	await process_frame
	await process_frame
	if T.plant_active("--plant-flat-bank"):
		arc.mesh = original
	var bank := arc.get_aabb().size.y
	ship.move_to(start, ship.heading)
	await process_frame
	await process_frame
	_t.check("the outer arc follows the rising bank and flattens on return", bank > 1.0 and arc.get_aabb().size.y < 0.01,
		"bank %.2f m, floor %.2f m" % [bank, arc.get_aabb().size.y])


func _advance(seconds: float) -> void:
	for i in roundi(seconds / _dt):
		_boss.advance(_dt)
		_boss.ship.step_radiators(_dt)


func _break_crane(hz: int) -> void:
	var ship = _boss.ship
	var hull: Transform3D = ship.hull.transform
	var deck := ship.get_node("Suspension") as Node3D
	var drive := ship.model.get_node("CraneDrive") as Node3D
	var winch := drive.get_node("Winch0") as Node3D
	var boom := ship.get_node("Boom0") as MeshInstance3D
	var shoe := Vector3.FORWARD * Boom.LENGTH
	var quiet := MotionPrefs.reduced_motion
	var roof := drive.get_node("WindingHouse") as MeshInstance3D
	var height := roof.get_aabb().end.y + drive.position.y
	var sweep
	for tick in 6 * hz:
		_advance(_dt)
		for h in _boss.active_hazards():
			if h.attack_id == "crane_0" and h.warn_fraction() >= 0.67:
				sweep = h
		if sweep != null:
			break
	if not _t.check("%d Hz the first winch reaches its loaded hold" % hz, is_instance_valid(sweep)):
		return
	var raised := winch.position
	if hz == 60 and T.plant_active("--plant-sagging-winch"):
		winch.position.y = 2.5
	var lift := winch.position.y
	# Measure the load above the level floor as the suspension pitches underneath.
	var top: float = ship.to_local(boom.to_global(shoe)).y
	_t.check("%d Hz the loaded winch and jib rise together above the roof" % hz, height > 12.5 and boom.visible
		and lift > 3.2 and top > 10.4 and boom.global_position.distance_to(winch.global_position) < 0.01,
		"bearing %.2f, shoe %.2f, tower %.2f" % [lift, top, height])
	winch.position = raised
	for i in 4:
		_game.combat.strike(ship.hull, "ram", 150.0)
		await physics_frame
		if _boss.staggered():
			break
	_advance(0.30)
	_t.check("%d Hz the loaded jack extends over the kneeling chassis" % hz,
		winch.position.y > 5.5 if not quiet else is_equal_approx(winch.position.y, lift))
	_advance(sweep.seconds_until_live() + 0.30)
	var high: float = deck.to_local(ship.cockpit_point()).y
	var was_up := boom.to_global(shoe).y
	var before: float = sweep.live_fraction()
	var old := deck.transform
	_game.player.smash_landing = ship.hull
	_game.combat.strike(ship.hull, "ram", 150.0)
	_game.player.smash_landing = null
	_advance(0.13)
	if hz == 60 and T.plant_active("--plant-rigid-deck"):
		deck.transform = old
	var fall := was_up - boom.to_global(shoe).y
	var moving: bool = sweep.is_live() and sweep.live_fraction() > before and before > 0.0
	var pitched := deck.basis.z.y < -0.25 and fall > 4.0
	var tip: Vector3 = boom.to_global(shoe)
	var floor_gap: float = tip.y - ship.magnets[0].global_position.y
	_t.check("%d Hz the arm stays on its bearing as the cockpit folds" % hz,
		boom.global_position.distance_to(winch.global_position) < 0.002)
	_t.check("%d Hz the breaking blow pitches the deck and drops the shoe while the sweep continues" % hz,
		_boss.chunks_left() == 3 and high > 10.9 and pitched != quiet and moving and floor_gap > 0.8 and ship.hull.transform == hull,
		"cockpit %.2f, pitch %.2f, drop %.2f, clearance %.2f" % [high, deck.basis.z.y, fall, floor_gap])
	_advance(0.34)
	_t.check("%d Hz the winch recovers before the live sweep ends" % hz, sweep.is_live() and boom.visible
		and deck.basis.z.y > -0.22 and winch.position.y > 3.9 and (quiet or boom.to_global(shoe).y > tip.y + 3.0))


func _furnace(hz: int) -> void:
	_boss.jump_to_phase(2)
	var bank := _boss.ship.get_node("Suspension/PortRadiator") as Node3D
	var left := bank.get_node("Stacks/Pressure") as MeshInstance3D
	var right := _boss.ship.get_node("Suspension/StarboardRadiator/Stacks/Pressure") as MeshInstance3D
	var mat := left.material_override as ShaderMaterial
	_advance(0.65)
	var low: Vector4 = mat.get_shader_parameter("heat")
	var wide := bank.rotation.z
	var charged := 0.0
	var peak := 0.0
	for i in 2 * hz:
		if _boss.active_hazards().size() > 0:
			break
		if is_instance_valid(_boss.preview()):
			var state: Vector4 = mat.get_shader_parameter("heat")
			charged = maxf(charged, state.x)
			peak = maxf(peak, wide - bank.rotation.z)
		_advance(_dt)
	if hz == 60 and T.plant_active("--plant-dead-stacks"):
		_boss.ship.stoke(null, false)
		_boss.ship.step_radiators(_dt)
	var vent: Vector4 = mat.get_shader_parameter("heat")
	if not _t.check("%d Hz the preview hands over to a slag ring" % hz, not _boss.active_hazards().is_empty()):
		return
	var slag = _boss.active_hazards().front()
	var quiet := MotionPrefs.reduced_motion or FlashGuard.on
	_t.check("%d Hz the pressure climbs the chimneys before the annulus commits and vents on that tick" % hz,
		low.x < 0.4 and charged > 0.95 and (peak > 0.24) != MotionPrefs.reduced_motion
		and left.is_visible_in_tree() and right.is_visible_in_tree() and right.material_override == mat
		and slag.attack_id == "slag_ring_a" and slag.age == 0.0 and vent.x > 0.98 and (vent.y > 0.7) != quiet
		and (vent.w < 1.0) == FlashGuard.on, "cold %s, pressure %.2f, travel %.2f, vent %s" % [low, charged, peak, vent])
	_advance(0.87)
	var hold: Vector4 = mat.get_shader_parameter("heat")
	_advance(slag.warn_seconds - slag.age + _dt)
	var strike: Vector4 = mat.get_shader_parameter("heat")
	_t.check("%d Hz the stripes hold without a jet and discharge on the damaging beat" % hz,
		hold.y == 0.0 and hold.x > 0.5 and slag.is_live() and (strike.y > 0.9) != quiet)
	_boss.jump_to_phase(3)
	_advance(0.60)
	_t.check("%d Hz the heat clears when the chimneys fold" % hz, not left.visible and not right.visible and not bank.visible)
