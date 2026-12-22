extends SceneTree

# PLANT --plant-dry-burrow -> [the first burrow winds the jaws and recoils on impact]
# PLANT --plant-closed-claws -> [stagger opens the cutters and marks the exposed socket]
# PLANT --plant-late-fracture -> [the deck cracks with the drop and the next deck arrives intact]
# PLANT --plant-stuck-debris -> [only the removed deck sheds plates and reduced motion hides them]
# PLANT --plant-stuck-halo -> [the Mind draws its halo up and snaps it down on the live lane]
# PLANT --plant-muted-slam -> [the miniboss draws in its slam and shows the weak window on landing]
# PLANT --plant-close-works -> [the hanging machinery clears the full boss camera arm]
# PLANT --plant-dark-hive -> [the Warden lights only its own enamel when stagger opens]
# PLANT --plant-missing-teeth -> [the inward marks follow the socket and remaining plates]
# PLANT --plant-still-dial -> [the Foreman winds the dial at lens height and releases it on impact]
# PLANT --plant-cracked-below -> [a lower deck stays intact throughout the warning above it]
# PLANT --plant-orbiting-clock -> [the Foreman dial stays on the mast as the active socket moves]

const Game := preload("res://src/game.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Discharge := preload("res://src/combat/core_discharge.gd")
const Warden := preload("res://src/combat/warden.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("boss_cues_fight_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	_game.ctx.calm = true
	ChallengeDials.set_overrides({"waking.weak_points": 0.0, "waking.phase_min_by_phase": [0.0, 0.0, 0.0, 0.0]})
	Harness.boot(_game)
	await _warden()
	await _miniboss()
	Harness.enter_world(_game, 2)
	var waking = Harness.module(_game, 2)
	_camera_clearance(waking)
	await _waking(waking)
	waking.exit_arena()
	await process_frame
	Harness.enter_world(_game, 3)
	var mind = Harness.module(_game, 3)
	await _mind(mind)
	mind.exit_arena()
	await process_frame
	ChallengeDials.reset()
	_game.free()
	await process_frame
	quit(_t.verdict())


func _warden() -> void:
	var hive := Warden.new()
	_game.ctx.root.add_child(hive)
	hive.global_position = _game.ctx.terrain.spawn_point(1) + Vector3.RIGHT * 72.0
	hive.setup(_game.player, _game.ctx.terrain, _game.ctx.root, Callable(_game.flow, "in_play"), 1.0,
		{"family": "swarm", "stage": 4, "mounting": "sinkhole", "harpoon_anchor": true})
	for i in 5:
		await process_frame
	var assets = _game.presentation.hero_assets
	var plate: StandardMaterial3D = assets.warden_of(hive).materials.ancient_enamel
	var shared: StandardMaterial3D = assets.material("ancient_enamel")
	var rest := plate.emission_energy_multiplier
	var spill := hive.get_node("WardenRing/ChargeSpill") as MeshInstance3D
	var light := spill.material_override as ShaderMaterial
	var closed: Vector4 = light.get_shader_parameter("ring")
	hive.apply_posture_hit({"gain": 100.0})
	for i in 5:
		await process_frame
	if T.plant_active("--plant-dark-hive"):
		plate.emission_enabled = false
	_t.check("the Warden lights only its own enamel when stagger opens",
		plate != shared and plate.emission_enabled and rest > 0.0 and plate.emission_energy_multiplier > rest)
	var exposed: Vector4 = light.get_shader_parameter("ring")
	hive.apply_posture_hit({"shatter": true, "take": 1, "dealt": 1.0})
	for i in 4:
		await process_frame
	if T.plant_active("--plant-missing-teeth"):
		spill.hide()
	var broken: Vector4 = light.get_shader_parameter("ring")
	_t.check("the inward marks follow the socket and remaining plates", spill.is_visible_in_tree() and spill.mesh != null
		and closed.z == 0.0 and exposed.z == 1.0 and broken.z == 0.0 and broken.x == closed.x - 1.0)
	hive.queue_free()
	await process_frame


func _miniboss() -> void:
	var terrain = _game.ctx.terrain
	var anchor: Vector3 = terrain.spawn_point(1)
	var ahead: Vector3 = anchor + terrain.entry_heading(1) * 14.0
	var at: Vector3 = terrain.drop_point(ahead.x, ahead.z, Miniboss.HALF_HEIGHT + 0.2)
	var mini = _game.ctx.spawner.spawn_enemy("miniboss", at)
	var socket := mini.find_child("CoreDischarge", true, false) as MultiMeshInstance3D
	var core := mini.find_child("MinibossCore", true, false) as MeshInstance3D
	var cue := socket.material_override as ShaderMaterial
	var wound := false
	var opened := false
	for i in 6 * Engine.physics_ticks_per_second:
		_game.player.reset_to(anchor)
		await physics_frame
		if T.plant_active("--plant-muted-slam"):
			socket.hide()
		if socket.visible and mini.telegraph() != null and cue.get_shader_parameter("beat") == Discharge.Beat.WIND:
			wound = wound or float(cue.get_shader_parameter("progress")) > 0.65
		if mini.is_weak():
			opened = socket.visible and cue.get_shader_parameter("beat") == Discharge.Beat.OPEN \
				and socket.global_position.is_equal_approx(core.global_position)
			break
	_t.check("the miniboss draws in its slam and shows the weak window on landing", wound and opened)


func _camera_clearance(mod) -> void:
	var hoists := mod.get_node("ArenaWakingDress/ShaftVents/Hoists") as MeshInstance3D
	if T.plant_active("--plant-close-works"):
		hoists.scale = Vector3.ONE * 0.85
	var required: float = ChaseCamera.PROFILES["boss"]["arm"] + 2.0
	var nearest := INF
	var origin: Vector3 = mod.arena_center()
	for v: Vector3 in hoists.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var at := hoists.global_transform * v - origin
		var beyond_bank: float = Vector2(at.x, at.z).length() - mod.PAD_RADIUS
		var above_bank: float = at.y - mod.BANK_RISE
		nearest = minf(nearest, maxf(beyond_bank, above_bank))
	_t.check("the hanging machinery clears the full boss camera arm",
		is_finite(nearest) and nearest > required, "nearest %.2f m, need >%.2f m" % [nearest, required])


func _waking(mod) -> void:
	var w = mod.warden
	var cutters := w.get_node("WakingKit/WakingMantle/Cutters") as MultiMeshInstance3D
	var skin := cutters.material_override as ShaderMaterial
	var socket := w.get_node("CoreDischarge") as MultiMeshInstance3D
	var light := socket.material_override as ShaderMaterial
	var top: Node = mod.floor_bodies()[1]
	var plate := top.get_node("PadDeckMesh").material_override as ShaderMaterial
	var below := mod.floor_bodies()[2].get_node("PadDeckMesh").material_override as ShaderMaterial
	var pieces := mod.get_node("ArenaWakingDress/ShaftVents/FallingPlates") as MeshInstance3D
	var original_y: float = mod.ground_height_at(mod.arena_center())
	var socket_moves := false
	var wound := false
	var struck := false
	for i in 8 * Engine.physics_ticks_per_second:
		await physics_frame
		if socket.visible and light.get_shader_parameter("beat") == Discharge.Beat.WIND:
			socket_moves = socket.global_position.is_equal_approx(w.family_point_at())
		if mod.attacks.is_empty() or mod.attacks.front().hazards.is_empty():
			continue
		var h = mod.attacks.front().hazards.front()
		if T.plant_active("--plant-dry-burrow"):
			skin.set_shader_parameter("stroke", Vector4.ZERO)
		var stroke: Vector4 = skin.get_shader_parameter("stroke")
		if not h.is_live():
			var aim = mod.attack_motion()
			var locked: bool = aim.family == "burrow" and aim.target.is_equal_approx(h.centre + h.heading * h.length)
			wound = wound or (locked and stroke.x > 0.7 and h.warn_fraction() > 0.7)
		elif h.live_fraction() < 0.2:
			var pressure: Vector4 = plate.get_shader_parameter("pressure")
			struck = h.has_node("AttackRupture") and stroke.y > 0.7 and pressure.y > 0.7
			break
	_t.check("the first burrow winds the jaws and recoils on impact", wound and struck and socket_moves)
	w.apply_posture_hit({"gain": 100.0})
	for i in ceili(0.36 * Engine.physics_ticks_per_second):
		await physics_frame
	if T.plant_active("--plant-closed-claws"):
		skin.set_shader_parameter("stroke", Vector4.ZERO)
	var spread: Vector4 = skin.get_shader_parameter("stroke")
	_t.check("stagger opens the cutters and marks the exposed socket",
		w.staggered() and spread.z > 0.95 and socket.visible and light.get_shader_parameter("beat") == Discharge.Beat.OPEN)
	w.apply_posture_hit({"shatter": true, "take": 1, "dealt": 1.0})
	var opening := false
	var cracked := false
	var released := false
	var intact := not pieces.visible
	var lower_intact := true
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if T.plant_active("--plant-late-fracture"):
			plate.set_shader_parameter("pressure", Vector4.ZERO)
		var deck: Vector4 = plate.get_shader_parameter("pressure")
		if mod.dropping_floor() == 1:
			intact = intact and not pieces.visible
			if T.plant_active("--plant-cracked-below"):
				below.set_shader_parameter("pressure", deck)
			lower_intact = lower_intact and below.get_shader_parameter("pressure").z == 0.0
			var synced := is_equal_approx(deck.z, mod.floor_warning_fraction())
			if deck.z < 0.2:
				opening = opening or (synced and socket.visible and light.get_shader_parameter("beat") == Discharge.Beat.BREAK)
			if deck.z > 0.8:
				cracked = cracked or synced
		elif not mod.floor_bodies().has(1):
			released = below.get_shader_parameter("pressure").z == 0.0 and mod.phase == 2
			break
	_t.check("the deck cracks with the drop and the next deck arrives intact", opening and cracked and released)
	_t.check("a lower deck stays intact throughout the warning above it", lower_intact)
	var falling := pieces.visible and is_equal_approx(pieces.global_position.y, original_y)
	var calm := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	await physics_frame
	var hidden := not pieces.visible
	MotionPrefs.reduced_motion = calm
	for i in ceili(1.2 * Engine.physics_ticks_per_second):
		await physics_frame
	if T.plant_active("--plant-stuck-debris"):
		pieces.show()
	_t.check("only the removed deck sheds plates and reduced motion hides them", intact and falling and hidden and not pieces.visible)


func _mind(mod) -> void:
	var halo := mod.find_child("MindPhaseCrown", true, false) as Node3D
	var dial := mod.find_child("ForemanDial", true, false) as MeshInstance3D
	var face := dial.material_override as ShaderMaterial
	var loaded := false
	var recoiled := false
	var centered := true
	var rose := false
	var struck := false
	for i in 8 * Engine.physics_ticks_per_second:
		await physics_frame
		if mod.attacks.is_empty() or mod.attacks.front().hazards.is_empty():
			continue
		var h = mod.attacks.front().hazards.front()
		if T.plant_active("--plant-stuck-halo"):
			halo.position.y = 0.0
		if T.plant_active("--plant-still-dial"):
			face.set_shader_parameter("stroke", Vector4.ZERO)
		if T.plant_active("--plant-orbiting-clock"):
			dial.position.x = 3.0
		var offset: Vector3 = dial.global_position - mod.warden.global_position
		centered = centered and Vector2(offset.x, offset.z).length() < 0.01
		var clock: Vector4 = face.get_shader_parameter("stroke")
		if not h.is_live():
			rose = rose or (halo.position.y > 0.55 and h.warn_fraction() > 0.7)
			loaded = loaded or (clock.x > 0.75 and dial.visible and absf(dial.global_position.y - mod.warden.family_point_at().y) < 0.1)
		else:
			# The hand opens the guard as it lands, so the halo drops to its open seat and the dial lets its wind go.
			struck = h.has_node("AttackRupture") and halo.position.y < -0.3
			recoiled = clock.x < 0.1 and clock.z > 0.0
			break
	_t.check("the Mind draws its halo up and snaps it down on the live lane", rose and struck)
	_t.check("the Foreman winds the dial at lens height and releases it on impact", loaded and recoiled)
	_t.check("the Foreman dial stays on the mast as the active socket moves", centered)
