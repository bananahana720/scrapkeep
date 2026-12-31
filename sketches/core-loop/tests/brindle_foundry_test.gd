extends SceneTree
# guards: src/boss/boss.gd _step_hazards _commit_slag
# guards: src/boss/hazard.gd descriptor

# PLANT --plant-outside-lamp -> [90 Hz one lamp behind the doors follows the throat and goes dark on closure]
# PLANT --plant-sagging-winch -> [60 Hz the loaded winch and jib rise together above the roof]
# PLANT --plant-rigid-deck -> [60 Hz the breaking blow pitches the deck and drops the shoe at the stopped sweep]
# PLANT --plant-dead-stacks -> [60 Hz the pressure climbs the chimneys before the annulus commits and vents on that tick]
# PLANT --plant-short-draw -> [60 Hz the magnet holds high and outboard as the field closes]
# PLANT --plant-stalled-wave -> [60 Hz the pressure wave leaves the wheels and reaches the marked rim]
# PLANT --plant-standing-sheet -> [no sheet stands higher than 0.3 m on the open floor while the slag ring burns]
# PLANT --plant-outward-fill -> [the slag ring's stripes gather from its outer edge while it charges]

const OpeningBeat := preload("res://src/boss/opening_beat.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Boom := preload("res://src/boss/crane_boom.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
# Metres across from which a mesh counts as a sheet.
const SHEET_WIDE_M := 6.0
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_foundry_test")
var _game
var _boss
var _dt := 0.0


func _initialize() -> void:
	_game = Game.new()
	_game.table = "park"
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
	var motion := MotionPrefs.reduced_motion
	var guard := FlashGuard.on
	for hz in [60, 90, 120]:
		_dt = 1.0 / hz
		MotionPrefs.reduced_motion = hz == 90
		FlashGuard.on = hz == 120
		if hz != 60:
			_boss.enter_arena(Vector3.FORWARD * 18.0)
		Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)
		_throat(hz)
		await _break_crane(hz)
		_furnace(hz)
		_boss.exit_arena()
	MotionPrefs.reduced_motion = false
	FlashGuard.on = false
	_dt = 1.0 / Engine.physics_ticks_per_second
	_boss.enter_arena(Vector3.FORWARD * 18.0)
	Harness.put_ball(_game, _boss.arena.global_position + Vector3.UP * 40.0)
	_flat_slag_ring()
	_boss.exit_arena()
	MotionPrefs.reduced_motion = motion
	FlashGuard.on = guard
	_game.queue_free()
	await process_frame
	await physics_frame
	quit(_t.verdict())


func _advance(seconds: float) -> void:
	for i in roundi(seconds / _dt):
		_boss.advance(_dt)
		_boss.ship.step_radiators(_dt)


# What shows on the arena floor apart from the Warden himself and the lights on the ground.
# The steam vents and their handwheels are built, not laid: the hook takes them high up on their pipes.
func _floor_meshes() -> Array:
	return _boss.arena.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool:
		return m.is_visible_in_tree() and m.get_script() != GroundLight and not _boss.ship.is_ancestor_of(m) \
			and not _boss.works.vents.any(func(vent: Node) -> bool: return vent.is_ancestor_of(m)))


# The preview, the whole charge and the first half second of the burn: the ring is light on the
# floor, and whatever wide thing else it lays there stays flat.
func _flat_slag_ring() -> void:
	var before := {}
	for mesh in _floor_meshes():
		before[mesh] = true
	_boss.jump_to_phase(2)
	var slag: Variant = null
	var seen := {}
	var tallest := 0.0
	var tallest_name := "none"
	var kinds := {}
	for i in roundi(30.0 / _dt):
		_advance(_dt)
		if slag == null:
			for h in _boss.active_hazards():
				if h.attack_id == "slag_ring_a":
					slag = h
			if slag != null:
				if T.plant_active("--plant-outward-fill"):
					slag.gathers = false
				if T.plant_active("--plant-standing-sheet"):
					var sheet := MeshInstance3D.new()
					sheet.mesh = CylinderMesh.new()
					sheet.mesh.top_radius = slag.r_in
					sheet.mesh.bottom_radius = slag.r_in
					sheet.mesh.height = 2.5
					sheet.position.y = 1.25
					_boss.arena.add_child(sheet)
		for mesh: MeshInstance3D in _floor_meshes():
			if before.has(mesh):
				continue
			var box: AABB = mesh.global_transform * mesh.get_aabb()
			# A sheet is wide: a thrown crate or a falling load is not one.
			if maxf(box.size.x, box.size.z) < SHEET_WIDE_M:
				continue
			seen[mesh] = true
			var top: float = box.end.y - _boss.arena.global_position.y
			if top > tallest:
				tallest = top
				tallest_name = String(mesh.name)
		if slag != null:
			if not slag.is_live():
				kinds[int(slag.light().get_instance_shader_parameter("fill").y)] = true
			elif slag.age > slag.warn_seconds + 0.5:
				break
	if not _t.check("the slag ring charges and burns", slag != null and slag.is_live()):
		return
	_t.check("no sheet stands higher than 0.3 m on the open floor while the slag ring burns", not seen.is_empty() and tallest <= 0.3,
		"%d wide meshes, tallest %.2f m (%s)" % [seen.size(), tallest, tallest_name])
	_t.check("the slag ring's stripes gather from its outer edge while it charges", kinds.keys() == [GroundLight.GATHER],
		"fill kinds %s" % str(kinds.keys()))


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
	# His first attack waits until he is introduced and in view, or for the opening's cap.
	for tick in ceili((6.0 + OpeningBeat.CAP_SECONDS) * hz):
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
	var drum: Vector3 = ship.to_local(ship.magnets[0].global_position)
	if hz == 60 and T.plant_active("--plant-short-draw"):
		drum.y = 9.65
	var field := ship.magnets[0].get_node("CraneField") as MeshInstance3D
	var rim: float = field.get_instance_shader_parameter("charge_radius")
	_t.check("%d Hz the magnet holds high and outboard as the field closes" % hz,
		(quiet or (drum.y > 10.7 and absf(drum.x) > 5.0)) and rim < 2.2, "drum %s, radius %.2f" % [drum, rim])
	# Returned loads buckle the hull. A bump alone cannot.
	for i in _boss.works.QUOTAS[1] - 1:
		_boss.works.score(1, _boss.works.mouth())
		await physics_frame
	_advance(0.30)
	_t.check("%d Hz the loaded jack extends over the kneeling chassis" % hz,
		winch.position.y > 5.5 if not quiet else is_equal_approx(winch.position.y, lift))
	_advance(sweep.seconds_until_live() + 0.30)
	var high: float = deck.to_local(ship.cockpit_point()).y
	var was_up := boom.to_global(shoe).y
	var before: float = sweep.live_fraction()
	var stopped_at: Vector3 = ship.magnets[0].global_position
	var track := ship.get_node("Scorch0") as MeshInstance3D
	var old := deck.transform
	# The final furnace impact cuts power to the other arm mid-sweep.
	for impact in _boss.works.QUOTAS[1] - _boss.works.hits:
		_boss.works.score(_boss.phase, _boss.works.mouth())
	_advance(0.13)
	if hz == 60 and T.plant_active("--plant-rigid-deck"):
		deck.transform = old
	var fall := was_up - boom.to_global(shoe).y
	var stopped: bool = before > 0.0 and _boss.active_hazards().is_empty() and not field.visible
	var passage: Vector4 = track.get_instance_shader_parameter("passage")
	stopped = stopped and track.visible and is_equal_approx(passage.y, before)
	var pitched := deck.basis.z.y < -0.25 and fall > 4.0
	var tip: Vector3 = boom.to_global(shoe)
	var floor_gap: float = tip.y - ship.magnets[0].global_position.y
	_t.check("%d Hz the arm stays on its bearing as the cockpit folds" % hz,
		not boom.visible if quiet else boom.visible and boom.global_position.distance_to(winch.global_position) < 0.002)
	_t.check("%d Hz the breaking blow pitches the deck and drops the shoe at the stopped sweep" % hz,
		_boss.chunks_left() == 3 and high > 10.9 and pitched != quiet and stopped and (quiet or floor_gap > 0.8) and ship.hull.transform == hull,
		"cockpit %.2f, pitch %.2f, drop %.2f, clearance %.2f" % [high, deck.basis.z.y, fall, floor_gap])
	_advance(0.30)
	_t.check("%d Hz the brake holds past the falling glass without advancing the hot track" % hz,
		(quiet or (deck.basis.z.y < -0.25 and boom.visible)) and _boss.active_hazards().is_empty()
		and stopped_at.distance_to(ship.magnets[0].global_position) < 0.01
		and is_equal_approx(track.get_instance_shader_parameter("passage").y, before))
	_advance(0.39)
	_t.check("%d Hz the jack recovers after the break hold" % hz, deck.basis.z.y > -0.22 and winch.position.y > 3.9)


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
	var wave := _boss.arena.get_node("PressureWave") as MeshInstance3D
	var first := INF
	var last := 0.0
	var end := INF
	var start := INF
	var continuous := true
	for i in 2 * hz:
		if _boss.active_hazards().size() > 0:
			break
		if is_instance_valid(_boss.preview()):
			var state: Vector4 = mat.get_shader_parameter("heat")
			charged = maxf(charged, state.x)
			if wave.visible:
				var radius := wave.global_basis.x.length()
				var centre: Vector3 = _boss.preview().centre
				if first == INF:
					first = radius
					start = wave.global_position.distance_to(_boss.ship.global_position)
				continuous = continuous and radius > last
				last = radius
				end = wave.global_position.distance_to(centre)
			peak = maxf(peak, wide - bank.rotation.z)
		_advance(_dt)
	if hz == 60 and T.plant_active("--plant-dead-stacks"):
		_boss.ship.stoke(null, false)
		_boss.ship.step_radiators(_dt)
	var vent: Vector4 = mat.get_shader_parameter("heat")
	if not _t.check("%d Hz the preview hands over to a slag ring" % hz, not _boss.active_hazards().is_empty()):
		return
	var slag = _boss.active_hazards().front()
	if hz == 60 and T.plant_active("--plant-stalled-wave"):
		last = first
	_t.check("%d Hz the pressure wave leaves the wheels and reaches the marked rim" % hz,
		first == INF if MotionPrefs.reduced_motion else continuous and first < 5.0 and start < 0.6 and end < 0.6 and absf(last - slag.r_in) < 0.6,
		"radii %.2f to %.2f, offsets %.2f to %.2f" % [first, last, start, end])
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


func _throat(hz: int) -> void:
	var mouth := _boss.ship.get_node("FurnaceThroat") as Node3D
	var lamps: Array = _game.find_children("BrindleThroat*", "OmniLight3D", true, false)
	if not _t.eq("one session lamp for the furnace", lamps.size(), 1):
		return
	var lamp := lamps[0] as OmniLight3D
	_boss.arena.step_lighting(1, true, 0.5)
	if hz == 90 and T.plant_active("--plant-outside-lamp"):
		lamp.global_position = mouth.to_global(Vector3.UP)
	var local := mouth.to_local(lamp.global_position)
	var lit := lamp.visible and not lamp.shadow_enabled and lamp.light_energy > 0.0
	_boss.arena.step_lighting(1, false, 0.5)
	_t.check("%d Hz one lamp behind the doors follows the throat and goes dark on closure" % hz,
		lit and local.y < 0.0 and local.y > -2.5 and local.slide(Vector3.UP).length() < 1.95
		and not lamp.visible and lamp.light_energy == 0.0)
