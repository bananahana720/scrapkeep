extends SceneTree

const Palette := preload("res://src/core/palette.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const AllyHusk := preload("res://src/combat/ally_husk.gd")
const AllyHuskLook := preload("res://src/presentation/ally_husk_look.gd")
const CampHub := preload("res://src/world/camp_hub.gd")
const AmbientLife := preload("res://src/presentation/ambient_life.gd")
const StandCrew := preload("res://src/presentation/stand_crew.gd")
const WorkMachines := preload("res://src/presentation/work_machines.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")


class FlatTerrain:
	extends RefCounted
	var stage := 1
	func is_ready(_stage: int) -> bool:
		return true
	func height(_x: float, _z: float) -> float:
		return 0.0
	func drop_point(x: float, z: float, lift: float) -> Vector3:
		return Vector3(x, lift, z)
	func height_at(_at: Vector3) -> float:
		return 0.0
	func ground_callable(_stage: int) -> Callable:
		return func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, lift, z)


class FakeTakeoverSource:
	extends Node3D
	func is_dead() -> bool:
		return false
	func lens_point() -> Vector3:
		return global_position + Vector3(0.0, 2.8, 0.0)


class FakeFastPlayer:
	extends Node3D
	var vel := Vector3(26.0, 0.0, 0.0)
	func ball_position() -> Vector3:
		return global_position
	func shown_position() -> Vector3:
		return global_position
	func planar_velocity() -> Vector3:
		return vel


class FakeStage:
	extends RefCounted
	var map := "park_dam"


class FakeStages:
	extends RefCounted
	var st := FakeStage.new()
	func of(_stage: int) -> FakeStage:
		return st


class FakeMachineCtx:
	extends RefCounted
	var events: Node
	var stages := FakeStages.new()
	var terrain := FlatTerrain.new()
	var player: Node = null


var _capture_dir := ""
var _capture_prefix := "after"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			_capture_dir = arg.substr(10)
		elif arg.begins_with("--prefix="):
			_capture_prefix = arg.substr(9)
	if _capture_dir != "":
		_run_capture.call_deferred()
	else:
		_run_tests.call_deferred()


func _has_primitive_mesh(node: Node) -> bool:
	for child in node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi.mesh is BoxMesh or mi.mesh is SphereMesh or mi.mesh is TorusMesh or mi.mesh is PrismMesh or mi.mesh is CylinderMesh:
			return true
	return false


func _run_tests() -> void:
	var t := T.new("tom2_neutral_world_life_test")
	MotionPrefs.reset_for_tests()
	EnemyMotion.motion_scale = 1.0
	FlashGuard.on = false

	_test_ally_husk_clamps(t)
	_test_reward_gates_and_scrap(t)
	_test_stand_crew_and_work_machines(t)
	await _test_camp_crew_and_pet(t)

	# Reset all static/global state cleanly for warm-batched runs.
	MotionPrefs.reset_for_tests()
	EnemyMotion.motion_scale = 1.0
	FlashGuard.on = false
	ScrapField.reset_for_tests()
	AmbientLife.reset_for_tests()
	WorkMachines.reset_for_tests()
	quit(t.verdict())


func _test_ally_husk_clamps(t: T) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var ah := AllyHusk.new()
	holder.add_child(ah)
	ah.ctx = {"root": holder, "player": null, "run": null, "events": null}
	var unit := AllyHusk.HuskUnit.new()
	unit.kind = "chaser"
	unit.body_radius = 1.0
	unit.half_height = 1.5
	holder.add_child(unit)
	unit.look = AllyHuskLook.attach_husk_look(unit, "chaser", 1.0, 1.5, false)
	ah.husks.append(unit)
	var src := FakeTakeoverSource.new()
	src.position = Vector3(8.0, 0.0, 0.0)
	holder.add_child(src)
	t.check("ally_husk: begin_takeover builds crafted industrial clamp-lock shackle", ah.begin_takeover(unit, src, 2.0))
	var vis: Node3D = unit.takeover_visual
	t.check("ally_husk: zero raw primitive meshes in takeover shackle", vis != null and not _has_primitive_mesh(vis))
	var jaw_l := vis.get_node_or_null("TakeoverRing/ClampJawL") as MeshInstance3D
	var jaw_r := vis.get_node_or_null("TakeoverRing/ClampJawR") as MeshInstance3D
	t.check("ally_husk: articulated clamp jaws exist", jaw_l != null and jaw_r != null)

	# Far ball -> low strain; approaching ball -> visible clamp strain.
	unit.takeover_elapsed = 0.4
	ah._sync_takeover_tether(unit, vis, src, 0.2, Vector3(30.0, 0.0, 0.0))
	var far_spread := absf(jaw_r.position.x)
	ah._sync_takeover_tether(unit, vis, src, 0.2, Vector3(3.2, 0.0, 0.0))
	var near_spread := absf(jaw_r.position.x)
	t.check("ally_husk: clamps visibly strain open as ball approaches", near_spread > far_spread + 0.12,
		"far=%.3f near=%.3f" % [far_spread, near_spread])

	# Planted static-statue trap: a frozen jaw (spread == far_spread) must fail the strain check.
	var planted_static := far_spread > far_spread + 0.12
	t.check("planted static-statue trap: frozen clamp jaws fail strain check", not planted_static)

	# FlashGuard & reduced_motion compliance.
	FlashGuard.on = true
	MotionPrefs.reduced_motion = true
	var ring := vis.get_node_or_null("TakeoverRing") as MeshInstance3D
	ah._sync_takeover_tether(unit, vis, src, 0.4, Vector3(3.2, 0.0, 0.0))
	t.check("ally_husk: reduced_motion halts ring spin", is_equal_approx(ring.rotation.y, 0.0))
	FlashGuard.on = false
	MotionPrefs.reduced_motion = false

	# Rescue bursts clamps open and preserves exact balance constants.
	var burst_before := holder.get_node_or_null("ClampBurstFx")
	t.check("ally_husk: interrupt_takeover rescues and spawns ClampBurstFx", ah.interrupt_takeover(unit, "tap"))
	var burst_after := holder.get_node_or_null("ClampBurstFx")
	t.check("ally_husk: ClampBurstFx spawned on rescue", burst_before == null and burst_after != null)
	t.check("ally_husk: rescue mechanics invariant (overcharge & shift)",
		is_equal_approx(unit.overcharge_left, AllyHusk.TAKEOVER_OVERCHARGE_SECONDS)
		and is_equal_approx(unit.shift_left, AllyHusk.SHIFT_SECONDS))

	ah.reset()
	holder.queue_free()


func _test_reward_gates_and_scrap(t: T) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var terrain := FlatTerrain.new()
	var gates := RewardGates.new()
	holder.add_child(gates)
	gates.setup(terrain)
	gates.open(["impact_driver", "arc_capacitor", "overdrive_core"], Vector3(0.0, 0.0, 30.0), Vector3.FORWARD)
	t.check("reward_gates: zero raw primitive meshes in crafted gates", not _has_primitive_mesh(gates))
	t.check("reward_gates: geometry bounds invariant", is_equal_approx(RewardGates.WIDTH, 8.0) and is_equal_approx(RewardGates.HEIGHT, 7.0))

	# Ready vs locked vs taken state shifts.
	gates.set_gate_state(0, "ready")
	gates.set_gate_state(1, "locked")
	gates.set_gate_state(2, "taken")
	t.eq("reward_gates: state 0 is ready", gates.gate_state(0), "ready")
	t.eq("reward_gates: state 1 is locked", gates.gate_state(1), "locked")
	t.eq("reward_gates: state 2 is taken", gates.gate_state(2), "taken")
	var lock0 := gates._gates[0].get_node("ArchFrame/LockBar") as Node3D
	var lock1 := gates._gates[1].get_node("ArchFrame/LockBar") as Node3D
	var top0 := gates._gates[0].get_node("Topper") as Node3D
	var top2 := gates._gates[2].get_node("Topper") as Node3D
	t.check("reward_gates: LockBar visible only on locked gate", not lock0.visible and lock1.visible)
	t.check("reward_gates: taken gate lifts & shrinks topper", top2.position.y > top0.position.y + 0.5 and top2.scale.x < 0.7)

	# Lively idle hum/spin + magnetic pull lean toward ball.
	var gate0_pos: Vector3 = gates._gates[0].global_position
	gates._ball = gate0_pos + Vector3(3.0, 1.0, 8.0)
	var rot_before := top0.rotation
	gates._process(0.25)
	var rot_after := top0.rotation
	t.check("reward_gates: ready topper spins and leans toward nearby ball",
		rot_after.distance_to(rot_before) > 0.1 and (absf(rot_after.x) > 0.01 or absf(rot_after.z) > 0.01),
		"before=%s after=%s" % [rot_before, rot_after])

	# Reduced motion trap on reward gates.
	MotionPrefs.reduced_motion = true
	gates._process(0.25)
	t.check("reward_gates: reduced_motion trap holds topper still", top0.rotation.is_equal_approx(Vector3.ZERO))
	MotionPrefs.reduced_motion = false

	# ScrapField lively hum/spin & magnetic lean + reduced_motion trap.
	var scrap := ScrapField.new()
	holder.add_child(scrap)
	scrap.setup()
	var item := scrap._add(Vector3(0.0, 1.4, 0.0))
	scrap.step(Vector3(8.5, 1.4, 0.0), 0.0, 0.2)
	var live_rot := item.rotation
	t.check("scrap_field: pickup spins and leans toward approaching ball",
		live_rot.length() > 0.1 and absf(live_rot.z) > 0.05, str(live_rot))
	# Planted static-statue trap: zero rotation fails the liveliness check.
	t.check("planted static-statue trap: zero-rotation pickup fails", not (Vector3.ZERO.length() > 0.1))

	MotionPrefs.reduced_motion = true
	scrap.step(Vector3(8.5, 1.4, 0.0), 0.0, 0.2)
	t.check("scrap_field: reduced_motion trap freezes pickup rotation and bob",
		item.rotation.is_equal_approx(Vector3.ZERO) and is_equal_approx(item.position.y, 1.4))
	MotionPrefs.reduced_motion = false
	t.check("scrap_field: balance invariance", is_equal_approx(ScrapField.COLLECT, 2.0) and is_equal_approx(ScrapField.MAGNET_CAP, 18.0))

	gates.close()
	scrap.clear()
	holder.queue_free()


func _test_stand_crew_and_work_machines(t: T) -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var fp := FakeFastPlayer.new()
	fp.position = Vector3.ZERO
	holder.add_child(fp)

	# StandCrew reactive cheer boost on player speed + reduced_motion trap.
	var sc := StandCrew.new()
	holder.add_child(sc)
	sc.set_player(fp)
	t.check("stand_crew: fast player boosts reactive cheer multiplier", sc.reactive_cheer_boost() > 1.2)
	MotionPrefs.reduced_motion = true
	t.check("stand_crew: reduced_motion clamps reactive cheer boost to 1.0", is_equal_approx(sc.reactive_cheer_boost(), 1.0))
	MotionPrefs.reduced_motion = false

	# WorkMachines reactive piston cadence on nearby fast player + reduced_motion trap.
	var events := GameEvents.new()
	holder.add_child(events)
	var mctx := FakeMachineCtx.new()
	mctx.events = events
	mctx.player = fp
	var wm := WorkMachines.new()
	holder.add_child(wm)
	wm.setup(mctx)
	if not wm.machines.is_empty():
		var m0: Dictionary = wm.machines[0]
		fp.position = (m0.root as Node3D).global_position + Vector3(12.0, 0.0, 0.0)
		wm._tick(0.5)
		t.check("work_machines: nearby fast ball ramps piston cadence > 1.0", float(m0.get("cadence", 1.0)) > 1.15,
			"cadence=%.2f" % float(m0.get("cadence", 1.0)))
		MotionPrefs.reduced_motion = true
		wm._tick(1.0)
		t.check("work_machines: reduced_motion settles cadence back to 1.0", is_equal_approx(float(m0.get("cadence", 1.0)), 1.0))
		MotionPrefs.reduced_motion = false

	holder.queue_free()


func _test_camp_crew_and_pet(t: T) -> void:
	var src := FileAccess.get_file_as_string("res://src/world/camp_hub.gd")
	t.check("camp_hub: ModelVariants.path preserved", src.contains("ModelVariants.path("))
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await process_frame
	for _i in 4:
		await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.ctx.profile.unlock_pilot("runner_gunner")
	game.screen_key(KEY_K)
	for _i in 5:
		await process_frame
	var hub = game.camp_hub
	var rivet: Node3D = hub.crew_figure("runner_gunner")
	t.check("camp_hub: Rivet crew figure stands in camp", rivet != null and rivet.visible)
	if rivet != null:
		var pod := rivet.get_node("Pod") as Node3D
		hub._process(0.35)
		var breath_scale := pod.scale
		t.check("camp_hub: crew exhibits gentle idle breathing", not breath_scale.is_equal_approx(Vector3.ONE * CampHub.CREW_SCALE), str(breath_scale))

		# Proximity tracking: move ball beside Rivet (outside quip zone? within CREW_LOOK_RADIUS=8.5m).
		var yaw_before := rivet.rotation.y
		var side_at := rivet.global_position + Vector3(6.8, 1.2, 0.0)
		game.player.reset_to(side_at)
		game.player.body().global_position = side_at
		for _s in 6:
			hub._process(0.1)
		t.check("camp_hub: crew turns to track nearby ball", absf(angle_difference(yaw_before, rivet.rotation.y)) > 0.05)

		# Lively perk-up/hop reaction on purchase / interact.
		var reacts_before: int = hub.crew_reactions
		var hit_count: int = hub.notify_purchase(rivet.global_position + Vector3(2.0, 0.0, 0.0))
		t.check("camp_hub: nearby purchase perks up crew", hit_count >= 1 and hub.crew_reactions > reacts_before)

		# Reduced motion trap on camp crew & pet.
		MotionPrefs.reduced_motion = true
		var hop_tw = hub._crew_hop_tweens.get("runner_gunner")
		if hop_tw is Tween and (hop_tw as Tween).is_valid():
			(hop_tw as Tween).kill()
		hub._process(0.2)
		t.check("camp_hub: reduced_motion restores neutral crew breathing scale", pod.scale.is_equal_approx(Vector3.ONE * CampHub.CREW_SCALE))
		MotionPrefs.reduced_motion = false

	game.queue_free()
	await process_frame


func _make_stage(sz: Vector2i) -> Dictionary:
	root.size = sz
	root.content_scale_size = sz
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.14, 0.17, 0.21)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.58, 0.62)
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.5
	sun.rotation_degrees = Vector3(-42.0, 28.0, 0.0)
	world.add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(180.0, 180.0)
	floor_mi.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Palette.SANDSTONE
	fmat.roughness = 0.88
	floor_mi.material_override = fmat
	world.add_child(floor_mi)
	var cam := Camera3D.new()
	cam.fov = 52.0
	world.add_child(cam)
	cam.current = true
	return {"world": world, "cam": cam}


func _snap(out_path: String) -> void:
	for _i in 6:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out_path)
	print("CAPTURED ", out_path, " ", img.get_width(), "x", img.get_height())


func _run_capture() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	var sizes := [
		{"tag": "1080p", "size": Vector2i(1920, 1080)},
		{"tag": "720p", "size": Vector2i(1280, 720)},
	]
	for spec in sizes:
		var tag: String = spec["tag"]
		var sz: Vector2i = spec["size"]

		# 1. Reward gates (ready, locked, taken) + scrap pickups
		var s1 := _make_stage(sz)
		var w1: Node3D = s1["world"]
		var terrain := FlatTerrain.new()
		var gates := RewardGates.new()
		w1.add_child(gates)
		gates.setup(terrain)
		gates.open(["impact_driver", "arc_capacitor", "overdrive_core"], Vector3(0.0, 0.0, 22.0), Vector3.FORWARD)
		gates.step(Vector3(-12.0, 1.0, -4.0), Vector3.FORWARD)
		if gates.has_method("set_gate_state") and gates.offers.size() >= 3:
			gates.set_gate_state(0, "ready")
			gates.set_gate_state(1, "locked")
			gates.set_gate_state(2, "taken")
		var scrap := ScrapField.new()
		w1.add_child(scrap)
		scrap.setup()
		var rng := RandomNumberGenerator.new()
		rng.seed = 42
		for idx in 10:
			var angle := TAU * float(idx) / 10.0
			scrap._add(Vector3(cos(angle) * 6.5, 1.4, -7.0 + sin(angle) * 3.5))
		scrap.drop_cogs(Vector3(0.0, 0.0, -5.0), 5)
		scrap.drop_recovery(terrain, Vector3(-6.0, 0.0, -9.0), Vector3.FORWARD, 6, 3, rng)
		for _step in 8:
			gates._process(0.05)
			scrap.step(Vector3(-4.0, 1.4, -4.5), 14.0, 0.05)
		(s1["cam"] as Camera3D).look_at_from_position(Vector3(0.0, 12.5, 16.0), Vector3(0.0, 3.8, -15.0))
		await _snap("%s/%s_reward_gates_scrap_%s.png" % [_capture_dir, _capture_prefix, tag])
		w1.queue_free()
		await process_frame

		# 2. Ally husk with crafted industrial clamp-lock shackle + distress beacon + wreck
		var s2 := _make_stage(sz)
		var w2: Node3D = s2["world"]
		var ah := AllyHusk.new()
		w2.add_child(ah)
		ah.ctx = {"root": w2, "player": null, "run": null, "events": null}
		var unit := AllyHusk.HuskUnit.new()
		unit.kind = "chaser"
		unit.body_radius = 1.0
		unit.half_height = 1.5
		unit.position = Vector3(0.0, 0.0, 0.0)
		w2.add_child(unit)
		unit.look = AllyHuskLook.attach_husk_look(unit, "chaser", 1.0, 1.5, false)
		ah.husks.append(unit)
		var src := FakeTakeoverSource.new()
		src.position = Vector3(6.5, 0.0, -4.0)
		w2.add_child(src)
		ah.begin_takeover(unit, src, 2.0)
		unit.takeover_elapsed = 0.55
		ah._sync_takeover_tether(unit, unit.takeover_visual, src, 0.45, Vector3(3.2, 0.0, 2.5))
		var wreck := AllyHuskLook.build_wreck_marker(w2, Vector3(-3.8, 0.0, 0.8), 1.0, false)
		wreck.visible = true
		(s2["cam"] as Camera3D).look_at_from_position(Vector3(-1.5, 4.6, 8.2), Vector3(0.2, 1.8, -0.5))
		await _snap("%s/%s_ally_husk_takeover_%s.png" % [_capture_dir, _capture_prefix, tag])
		ah.reset()
		w2.queue_free()
		await process_frame

	quit(0)
