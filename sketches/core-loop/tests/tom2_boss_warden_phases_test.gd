extends SceneTree

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const WeakPart := preload("res://src/boss/weak_part.gd")
const WeakPoints := preload("res://src/boss/weak_points.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const WakingDress := preload("res://src/boss/waking_dress.gd")
const MindDress := preload("res://src/boss/mind_dress.gd")
const ArenaBowlDress := preload("res://src/presentation/arena_bowl_dress.gd")
const ArenaWakingDress := preload("res://src/presentation/arena_waking_dress.gd")
const ArenaMindDress := preload("res://src/presentation/arena_mind_dress.gd")
const WardenLook := preload("res://src/combat/warden_look.gd")
const WardenKit := preload("res://src/combat/warden_kit.gd")
const Roster := preload("res://src/combat/roster.gd")
const BossHarness := preload("res://tests/doubles/boss_harness.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const OffscreenWindow := preload("res://tools/offscreen_window.gd")

var _t := T.new("tom2_boss_warden_phases_test")
var _capture_dir := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			_capture_dir = arg.trim_prefix("--capture-dir=")
	if _capture_dir != "":
		OffscreenWindow.apply(root)
		_run_capture.call_deferred()
	else:
		_run.call_deferred()


func _run() -> void:
	FlashGuard.on = false
	MotionPrefs.reduced_motion = false
	_check_weak_part_craft_and_traps()
	_check_warden_kit_and_traps()
	await _check_live_bosses_and_wardens()
	_cleanup_static()
	quit(_t.verdict())


func _cleanup_static() -> void:
	FlashGuard.on = false
	MotionPrefs.reduced_motion = false
	WeakPart.reset_for_tests()
	WardenLook.reset_for_tests()
	WardenKit.reset_for_tests()
	Requisition.reset_for_tests()
	WakingDress.reset_for_tests()
	MindDress.reset_for_tests()
	ArenaBowlDress.reset_for_tests()
	ArenaWakingDress.reset_for_tests()
	ArenaMindDress.reset_for_tests()


func _primitive_meshes(node: Node) -> Array:
	var bad := []
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is BoxMesh or mi.mesh is CylinderMesh or mi.mesh is SphereMesh or mi.mesh is TorusMesh:
			bad.append(mi.name)
	return bad


func _has_phase_escalation(p1: Dictionary, p2: Dictionary, p3: Dictionary, stag: Dictionary, key: String) -> bool:
	var v1 := float(p1.get(key, 0.0))
	var v2 := float(p2.get(key, 0.0))
	var v3 := float(p3.get(key, 0.0))
	var vs := float(stag.get(key, 0.0))
	return v2 > v1 + 0.01 and v3 > v2 + 0.01 and not is_equal_approx(vs, v1)


func _check_weak_part_craft_and_traps() -> void:
	var part := WeakPart.new()
	root.add_child(part)
	part.setup("reactor_hatch_1", Vector3.BACK)
	var prims := _primitive_meshes(part)
	_t.check("WeakPart uses zero raw BoxMesh/PrimitiveMesh across shuttered assembly", prims.is_empty(), str(prims))
	var plate := WeakPart.make_plate()
	_t.check("WeakPart.make_plate uses sculpted ArrayMesh", plate.mesh is ArrayMesh and _primitive_meshes(plate).is_empty())
	plate.free()

	# Planted greybox-weakpart trap: verify detector catches a raw BoxMesh control.
	var greybox_trap := Node3D.new()
	var trap_mi := MeshInstance3D.new()
	trap_mi.name = "PlantedGreyboxWeakPart"
	trap_mi.mesh = BoxMesh.new()
	greybox_trap.add_child(trap_mi)
	_t.check("planted trap: greybox BoxMesh weakpart is caught by primitive detector", not _primitive_meshes(greybox_trap).is_empty())
	greybox_trap.free()

	part.set_state(WeakPoints.SHUT)
	var shut_state: Dictionary = part.visual_state()
	_t.check("WeakPart SHUT hides shutters and emits no light", not shut_state["shutters_visible"] and int(shut_state["lit_count"]) == 0)

	part.set_state(WeakPoints.OPEN)
	part._process(0.16)
	var open_state: Dictionary = part.visual_state()
	_t.check("WeakPart OPEN splays 4 shutters and lights pulsing ancient-green core + notches",
		open_state["shutters_visible"] and int(open_state["shutter_count"]) == 4 and int(open_state["lit_count"]) >= 10, str(open_state))

	MotionPrefs.reduced_motion = true
	var before_rot: float = part._notches.rotation.z
	part._process(0.25)
	_t.check("WeakPart OPEN freezes oscillation under reduced_motion", is_equal_approx(part._notches.rotation.z, before_rot))
	MotionPrefs.reduced_motion = false

	part.set_state(WeakPoints.BROKEN)
	part._process(0.16)
	var broken_state: Dictionary = part.visual_state()
	_t.check("WeakPart BROKEN shows charred housing + smoke vents with zero emission",
		broken_state["wreck_visible"] and int(broken_state["smoke_count"]) >= 4 and int(broken_state["lit_count"]) == 0, str(broken_state))
	part.free()

	# Planted static-phase trap: verify escalation check rejects a static phase snapshot.
	var static_row := {"shutter_deg": 10.0}
	_t.check("planted trap: static phase control fails escalation check",
		not _has_phase_escalation(static_row, static_row, static_row, static_row, "shutter_deg"))


func _check_warden_kit_and_traps() -> void:
	for fam in [Roster.REACTOR, Roster.SWARM, Roster.MIND]:
		var mock := _MockWarden.new()
		var kit := WardenKit.new()
		root.add_child(kit)
		kit.build(mock, fam)
		var prims := _primitive_meshes(kit)
		_t.check("WardenKit (%s) uses zero raw PrimitiveMesh canisters" % fam, prims.is_empty(), str(prims))
		mock.chunks = 4
		kit.update(0.05)
		var s1: Dictionary = kit.phase_visual_state()
		mock.chunks = 3
		kit.update(0.05)
		var s2: Dictionary = kit.phase_visual_state()
		mock.chunks = 2
		kit.update(0.05)
		var s3: Dictionary = kit.phase_visual_state()
		mock.is_staggered = true
		kit.update(0.05)
		var ss: Dictionary = kit.phase_visual_state()
		_t.check("WardenKit (%s) escalates shutter angle across Phase 1->2->3->Staggered" % fam,
			_has_phase_escalation(s1, s2, s3, ss, "shutter_deg") and float(ss["shutter_deg"]) > float(s3["shutter_deg"]),
			"%s -> %s -> %s -> %s" % [s1["shutter_deg"], s2["shutter_deg"], s3["shutter_deg"], ss["shutter_deg"]])
		kit.free()


func _check_live_bosses_and_wardens() -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.ctx.calm = true
	game.ctx.spawner = game.combat

	# 1. Brindle + Slag Bowl Arena
	BossHarness.start_run(game)
	BossHarness.enter(game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	var ship = game.boss.ship
	_t.check("Brindle Requisition keeps 0 PrimitiveMesh with shuttered cap vents and dorsal core", _primitive_meshes(ship).is_empty())
	game.boss.jump_to_phase(1)
	await physics_frame
	var b1: Dictionary = ship.phase_visual_state()
	game.boss.jump_to_phase(2)
	await physics_frame
	var b2: Dictionary = ship.phase_visual_state()
	game.boss.jump_to_phase(3)
	await physics_frame
	var b3: Dictionary = ship.phase_visual_state()
	ship._staggered = true
	ship._apply_phase_visuals(0.05)
	var bs: Dictionary = ship.phase_visual_state()
	_t.check("Brindle escalates shutter angle and furnace energy across Phase 1->2->3->Staggered",
		_has_phase_escalation(b1, b2, b3, bs, "shutter_deg") and _has_phase_escalation(b1, b2, b3, bs, "furnace_energy")
		and float(bs["cadence_scale"]) < float(b1["cadence_scale"]),
		"shutters=%s/%s/%s/%s furnace=%s/%s/%s/%s" % [b1["shutter_deg"], b2["shutter_deg"], b3["shutter_deg"], bs["shutter_deg"],
			b1["furnace_energy"], b2["furnace_energy"], b3["furnace_energy"], bs["furnace_energy"]])

	var bowl_rim = game.boss.arena.get_node_or_null("ArenaBowlDress/SlagBowlPhaseRim")
	if _t.check("Slag Bowl arena attaches SlagBowlPhaseRim with 0 PrimitiveMesh",
		bowl_rim != null and _primitive_meshes(bowl_rim).is_empty()):
		bowl_rim.set_phase_state(1, false)
		var r1: Dictionary = bowl_rim.phase_visual_state()
		bowl_rim.set_phase_state(2, false)
		var r2: Dictionary = bowl_rim.phase_visual_state()
		bowl_rim.set_phase_state(3, false)
		var r3: Dictionary = bowl_rim.phase_visual_state()
		bowl_rim.set_phase_state(3, true)
		var rs: Dictionary = bowl_rim.phase_visual_state()
		_t.check("Slag Bowl rim crucible shutters escalate across Phase 1->2->3->Staggered",
			_has_phase_escalation(r1, r2, r3, rs, "shutter_deg") and float(rs["shutter_deg"]) > float(r3["shutter_deg"]))
	game.boss.exit_arena()
	await physics_frame

	# 2. Waking Pit + ArenaWakingDress
	Harness.boot(game)
	Harness.enter_world(game, 2)
	var wmod = Harness.module(game, 2)
	await physics_frame
	var wdress = wmod._dress
	var wad = wmod._arena_dress
	if _t.check("Waking boss & arena dress attach cleanly", wdress != null and wad != null):
		_t.check("WakingPhaseShroud uses 0 PrimitiveMesh", _primitive_meshes(wdress.kit).is_empty())
		wmod.phase = 1
		wdress._open = false
		wdress._step_phase_visuals(wmod.warden, 0.05)
		wad._step_phase_escalation(0.05)
		var w1: Dictionary = wdress.phase_visual_state()
		var wa1: Dictionary = wad.phase_visual_state()
		wmod.phase = 2
		wdress._step_phase_visuals(wmod.warden, 0.05)
		wad._step_phase_escalation(0.05)
		var w2: Dictionary = wdress.phase_visual_state()
		var wa2: Dictionary = wad.phase_visual_state()
		wmod.phase = 3
		wdress._step_phase_visuals(wmod.warden, 0.05)
		wad._step_phase_escalation(0.05)
		var w3: Dictionary = wdress.phase_visual_state()
		var wa3: Dictionary = wad.phase_visual_state()
		wdress._open = true
		wdress._step_phase_visuals(wmod.warden, 0.05)
		var ws: Dictionary = wdress.phase_visual_state()
		_t.check("Waking boss escalates shutter angle and crown spin across Phase 1->2->3->Staggered",
			_has_phase_escalation(w1, w2, w3, ws, "shutter_deg") and _has_phase_escalation(w1, w2, w3, ws, "crown_spin_rate")
			and float(ws["crown_spin_rate"]) < float(w1["crown_spin_rate"]))
		_t.check("Waking arena rim heat escalates across Phase 1->2->3",
			float(wa2["rim_heat"]) > float(wa1["rim_heat"]) + 0.1 and float(wa3["rim_heat"]) > float(wa2["rim_heat"]) + 0.1)
	wmod.exit_arena()
	await physics_frame

	# 3. Mind + ArenaMindDress
	Harness.enter_world(game, 3)
	var mmod = Harness.module(game, 3)
	await physics_frame
	var mdress = mmod._dress
	var mad = mmod._arena_dress
	if _t.check("Mind boss & arena dress attach cleanly", mdress != null and mad != null):
		_t.check("Mind phase assemblies use 0 PrimitiveMesh", _primitive_meshes(mdress.base).is_empty() and _primitive_meshes(mdress.kit).is_empty())
		mmod.phase = 1
		mdress._phase = 1
		mdress._open = false
		mdress._step_phase_visuals(0.05)
		mad._process(0.05)
		var m1: Dictionary = mdress.phase_visual_state()
		var ma1: Dictionary = mad.phase_visual_state()
		mmod.phase = 2
		mdress._phase = 2
		mdress._step_phase_visuals(0.05)
		mad._process(0.05)
		var m2: Dictionary = mdress.phase_visual_state()
		var ma2: Dictionary = mad.phase_visual_state()
		mmod.phase = 3
		mdress._phase = 3
		mdress._step_phase_visuals(0.05)
		mad._process(0.05)
		var m3: Dictionary = mdress.phase_visual_state()
		var ma3: Dictionary = mad.phase_visual_state()
		mdress._open = true
		mdress._step_phase_visuals(0.05)
		var ms: Dictionary = mdress.phase_visual_state()
		_t.check("Mind boss escalates crown vanes and lens iris across Phase 1->2->3->Staggered",
			_has_phase_escalation(m1, m2, m3, ms, "iris_deg") and float(m3["vane_deg"]) > float(m2["vane_deg"]) and float(m2["vane_deg"]) > float(m1["vane_deg"]))
		_t.check("Mind arena rim pylons and ribs escalate across Phase 1->2->3",
			float(ma2["pylon_lift"]) > float(ma1["pylon_lift"]) + 0.5 and float(ma3["pylon_lift"]) > float(ma2["pylon_lift"]) + 0.5
			and float(ma3["rib_flare"]) > float(ma1["rib_flare"]) + 0.1)
	mmod.exit_arena()
	game.free()


class _MockWarden extends RefCounted:
	var chunks := 4
	var is_staggered := false
	var is_open := false
	var mounting := ""
	var harpoon_anchor := false

	func chunks_left() -> int:
		return chunks

	func staggered() -> bool:
		return is_staggered

	func family_open() -> bool:
		return is_open

	func flat_to_ball() -> Vector3:
		return Vector3.FORWARD * 10.0


func _run_capture() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	FlashGuard.on = false
	MotionPrefs.reduced_motion = false
	await _capture_brindle_sheet(_capture_dir.path_join("frame_a_1920x1080.png"), Vector2i(1920, 1080))
	await _capture_warden_sheet(_capture_dir.path_join("frame_b_1280x720.png"), Vector2i(1280, 720))
	await _capture_weakpart_and_bosses_sheet(_capture_dir.path_join("frame_c_1920x1080.png"), Vector2i(1920, 1080))
	await _capture_planted_control_sheet(_capture_dir.path_join("frame_d_control_1920x1080.png"), Vector2i(1920, 1080))
	_cleanup_static()
	print("CAPTURE_OK ", _capture_dir)
	quit(0)


func _make_stage(sz: Vector2i, bg: Color) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = sz
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.own_world_3d = true
	root.add_child(vp)
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.64)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.glow_bloom = 0.25
	world_env.environment = env
	vp.add_child(world_env)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.65
	key.light_color = Color(1.0, 0.95, 0.88)
	key.rotation_degrees = Vector3(-38.0, 34.0, 0.0)
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_energy = 0.75
	rim.light_color = Color(0.70, 0.85, 1.0)
	rim.rotation_degrees = Vector3(-18.0, -142.0, 0.0)
	vp.add_child(rim)
	var cam := Camera3D.new()
	cam.fov = 42.0
	cam.current = true
	vp.add_child(cam)
	var holder := Node3D.new()
	vp.add_child(holder)
	return {"vp": vp, "cam": cam, "holder": holder}


func _snap(vp: SubViewport) -> Image:
	await process_frame
	await process_frame
	await process_frame
	return vp.get_texture().get_image()


func _compose_2x2(images: Array[Image], out_size: Vector2i, out_path: String) -> void:
	var half := Vector2i(out_size.x / 2, out_size.y / 2)
	var sheet := Image.create(out_size.x, out_size.y, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.06, 0.07, 0.09, 1.0))
	var offsets := [Vector2i(0, 0), Vector2i(half.x, 0), Vector2i(0, half.y), Vector2i(half.x, half.y)]
	for i in mini(images.size(), 4):
		var img := images[i]
		if img.get_format() != Image.FORMAT_RGBA8:
			img.convert(Image.FORMAT_RGBA8)
		if img.get_size() != half:
			img.resize(half.x, half.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, half), offsets[i])
	sheet.save_png(out_path)


func _capture_brindle_sheet(out_path: String, out_size: Vector2i) -> void:
	var half := Vector2i(out_size.x / 2, out_size.y / 2)
	var st := _make_stage(half, Color(0.11, 0.10, 0.11))
	var holder: Node3D = st["holder"]
	var cam: Camera3D = st["cam"]
	var floor_mi := MeshInstance3D.new()
	var floor_m := PlaneMesh.new()
	floor_m.size = Vector2(60.0, 60.0)
	floor_mi.mesh = floor_m
	var floor_mat := Palette.solid(Color("343733"))
	floor_mat.roughness = 0.9
	floor_mi.material_override = floor_mat
	holder.add_child(floor_mi)

	var ship := Requisition.new()
	holder.add_child(ship)
	ship.build(null)
	ship.show_cranes(true)
	cam.position = Vector3(13.5, 9.8, 13.8)
	cam.look_at(Vector3(0.0, 3.8, -0.4), Vector3.UP)

	var imgs: Array[Image] = []
	# Q1: Phase 1
	ship._phase = 1
	ship._staggered = false
	ship.open_caps(false)
	ship._apply_phase_visuals(0.0)
	imgs.append(await _snap(st["vp"]))
	# Q2: Phase 2 (Furnace)
	ship._phase = 2
	ship._staggered = false
	ship.open_caps(true)
	ship._apply_phase_visuals(0.25)
	imgs.append(await _snap(st["vp"]))
	# Q3: Phase 3 (Scuttle)
	ship._phase = 3
	ship._staggered = false
	ship.shed_armour()
	ship.cockpit_open(true)
	ship.open_caps(true)
	ship._apply_phase_visuals(0.25)
	imgs.append(await _snap(st["vp"]))
	# Q4: Staggered
	ship._phase = 3
	ship._staggered = true
	ship.cockpit_open(true)
	ship.open_caps(true)
	ship._apply_phase_visuals(0.25)
	imgs.append(await _snap(st["vp"]))
	_compose_2x2(imgs, out_size, out_path)
	(st["vp"] as SubViewport).queue_free()
	await process_frame


func _capture_warden_sheet(out_path: String, out_size: Vector2i) -> void:
	var half := Vector2i(out_size.x / 2, out_size.y / 2)
	var st := _make_stage(half, Color(0.09, 0.11, 0.13))
	var holder: Node3D = st["holder"]
	var cam: Camera3D = st["cam"]
	var floor_mi := MeshInstance3D.new()
	var floor_m := PlaneMesh.new()
	floor_m.size = Vector2(40.0, 40.0)
	floor_mi.mesh = floor_m
	floor_mi.material_override = Palette.solid(Color("2b3036"))
	holder.add_child(floor_mi)

	var mock := _MockStageWarden.new()
	holder.add_child(mock)
	mock.position = Vector3(0.0, 3.2, 0.0)
	var look := WardenLook.new()
	mock.add_child(look)
	look.build(mock, 3.2)
	var kit := WardenKit.new()
	mock.add_child(kit)
	kit.build(mock, Roster.REACTOR)
	cam.position = Vector3(8.5, 6.2, 9.2)
	cam.look_at(Vector3(0.0, 4.2, 0.0), Vector3.UP)

	var imgs: Array[Image] = []
	for spec in [[4, false, 0.0], [3, false, 50.0], [2, false, 85.0], [2, true, 100.0]]:
		mock.chunks = int(spec[0])
		mock.is_staggered = bool(spec[1])
		mock.posture_val = float(spec[2])
		for _f in 18:
			look.update(0.05)
			kit.update(0.05)
		imgs.append(await _snap(st["vp"]))
	_compose_2x2(imgs, out_size, out_path)
	(st["vp"] as SubViewport).queue_free()
	await process_frame


func _capture_weakpart_and_bosses_sheet(out_path: String, out_size: Vector2i) -> void:
	var half := Vector2i(out_size.x / 2, out_size.y / 2)
	var st := _make_stage(half, Color(0.10, 0.11, 0.12))
	var holder: Node3D = st["holder"]
	var cam: Camera3D = st["cam"]
	var part := WeakPart.new()
	holder.add_child(part)
	part.setup("capture_hatch", Vector3.BACK)
	cam.position = Vector3(2.2, 1.3, -4.6)
	cam.look_at(Vector3.ZERO, Vector3.UP)

	var imgs: Array[Image] = []
	part.set_state(WeakPoints.SHUT)
	imgs.append(await _snap(st["vp"]))
	part.set_state(WeakPoints.OPEN)
	part._process(0.18)
	imgs.append(await _snap(st["vp"]))
	part.set_state(WeakPoints.BROKEN)
	part._process(0.35)
	imgs.append(await _snap(st["vp"]))
	part.queue_free()
	await process_frame

	# Q4: Shuttered Reactor + Hive + Mind WardenKit showcase in Staggered/Open state
	var mocks := []
	var fams := [Roster.REACTOR, Roster.SWARM, Roster.MIND]
	for i in fams.size():
		var m := _MockStageWarden.new()
		m.chunks = 2
		m.is_staggered = true
		m.is_open = true
		m.position = Vector3((float(i) - 1.0) * 6.2, 0.0, 0.0)
		holder.add_child(m)
		var k := WardenKit.new()
		m.add_child(k)
		k.build(m, fams[i])
		k.update(0.2)
		mocks.append(m)
	cam.position = Vector3(0.0, 7.2, 13.5)
	cam.look_at(Vector3(0.0, 4.5, 0.0), Vector3.UP)
	imgs.append(await _snap(st["vp"]))
	_compose_2x2(imgs, out_size, out_path)
	(st["vp"] as SubViewport).queue_free()
	await process_frame


func _capture_planted_control_sheet(out_path: String, out_size: Vector2i) -> void:
	var half := Vector2i(out_size.x / 2, out_size.y / 2)
	var st := _make_stage(half, Color(0.10, 0.10, 0.11))
	var holder: Node3D = st["holder"]
	var cam: Camera3D = st["cam"]
	var grey := Palette.solid(Color(0.42, 0.44, 0.46))
	var slab := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.2, 2.4, 0.8)
	slab.mesh = bm
	slab.material_override = grey
	holder.add_child(slab)
	cam.position = Vector3(2.2, 1.3, -4.6)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	var imgs: Array[Image] = []
	for _q in 4:
		imgs.append(await _snap(st["vp"]))
	_compose_2x2(imgs, out_size, out_path)
	(st["vp"] as SubViewport).queue_free()
	await process_frame


class _MockStageWarden extends Node3D:
	var chunks := 4
	var is_staggered := false
	var is_open := false
	var posture_val := 0.0
	var mounting := ""
	var harpoon_anchor := false

	func fight() -> String:
		return "posture"

	func chunks_left() -> int:
		return chunks

	func staggered() -> bool:
		return is_staggered

	func family_open() -> bool:
		return is_open

	func posture() -> float:
		return posture_val

	func charge_fraction() -> float:
		return 0.0

	func integrity() -> float:
		return float(chunks) / 4.0

	func flat_to_ball() -> Vector3:
		return Vector3(0.0, 0.0, 10.0)

	func make_plate_material(_mask) -> StandardMaterial3D:
		var mat := Palette.solid(Palette.SLATE)
		mat.roughness = 0.58
		mat.metallic = 0.36
		return mat

