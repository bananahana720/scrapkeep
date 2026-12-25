extends SceneTree

const T := preload("res://tests/support/t.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const EventView := preload("res://src/world/event_view.gd")
const TerrainEventView := preload("res://src/world/terrain_event_view.gd")
const TerrainEvent := preload("res://src/world/terrain_event.gd")
const CaveIns := preload("res://src/world/events/cave_ins.gd")
const CaveInView := preload("res://src/world/events/cave_in_view.gd")
const PocketFog := preload("res://src/world/events/pocket_fog.gd")
const Fleet := preload("res://src/world/events/fleet.gd")
const Flood := preload("res://src/world/flood.gd")
const FloodCycle := preload("res://src/world/flood_cycle.gd")
const OffscreenWindow := preload("res://tools/offscreen_window.gd")

var _t := T.new("tom4_world_events_craft_test")


class MockTerrain extends RefCounted:
	var environment: Environment = null

	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, lift: float) -> Vector3:
		return Vector3(x, lift, z)

	func map() -> RefCounted:
		var holder := RefCounted.new()
		return holder


class MockDirector extends RefCounted:
	var terrain: Array = []


func _initialize() -> void:
	var capture_out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-out="):
			capture_out = arg.substr("--capture-out=".length())
	if capture_out != "":
		OffscreenWindow.apply(root)
		_run_capture.call_deferred(capture_out)
		return
	_reset_all()
	_check_event_view()
	_check_terrain_event_view()
	_check_cave_ins()
	_check_pocket_fog()
	_check_fleet()
	_check_flood()
	_check_planted_greybox_traps()
	_reset_all()
	quit(_t.verdict())


func _run_capture(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var crafted := _build_showcase_scene(false)
	root.add_child(crafted)
	var fog_node := crafted.get_node_or_null("ShowcaseFog")
	if fog_node != null:
		fog_node.setup(Vector3(4.5, 0.0, 0.5), Vector3(14.0, 5.2, 14.0), 3.2, 10.0, 7)
		fog_node.begin(2)
		fog_node._event("telegraph", fog_node.event_row(), {})
		fog_node._event("land", fog_node.event_row(), {})
	await _snap_viewport(out_dir.path_join("sample_01_1920x1080.png"), Vector2i(1920, 1080))
	await _snap_viewport(out_dir.path_join("sample_02_1280x720.png"), Vector2i(1280, 720))
	crafted.queue_free()
	await process_frame
	await process_frame

	var control := _build_showcase_scene(true)
	root.add_child(control)
	await _snap_viewport(out_dir.path_join("sample_03_1920x1080.png"), Vector2i(1920, 1080))
	control.queue_free()
	await process_frame
	print("CAPTURE_DONE ", out_dir)
	quit(0)


func _snap_viewport(path: String, size: Vector2i) -> void:
	root.size = size
	for _i in 6:
		await process_frame
	var img := root.get_texture().get_image()
	var err := img.save_png(path)
	print("CAPTURED ", path, " ", img.get_width(), "x", img.get_height(), " err=", err)


func _build_showcase_scene(raw_control: bool) -> Node3D:
	var stage := Node3D.new()
	stage.name = "ShowcaseStage"

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = Palette.workshop_sky()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_node.environment = env
	stage.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff1d8")
	sun.light_energy = 1.65
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-38.0, 32.0, 0.0)
	stage.add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(180.0, 180.0)
	ground.mesh = plane
	ground.material_override = CraftPropMeshes.weathered_material(Palette.SANDSTONE.darkened(0.28), 0.9, 0.05, 0.0, "showcase_ground")
	stage.add_child(ground)

	var cam := Camera3D.new()
	cam.fov = 48.0
	stage.add_child(cam)
	cam.look_at_from_position(Vector3(0.0, 13.5, 29.0), Vector3(0.0, 3.6, -3.0), Vector3.UP)
	cam.current = true

	var ball := MeshInstance3D.new()
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = 0.92
	ball_mesh.height = 1.84
	ball.mesh = ball_mesh
	ball.material_override = Palette.ball_material()
	ball.position = Vector3(0.0, 0.92, 11.5)
	stage.add_child(ball)

	if raw_control:
		var raw_front := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(34.0, 5.0, 3.0)
		raw_front.mesh = fb
		raw_front.material_override = Palette.water(Palette.VERDIGRIS.lerp(Palette.ARC, 0.5))
		raw_front.position = Vector3(0.0, 3.2, -14.0)
		stage.add_child(raw_front)

		var raw_dust := MeshInstance3D.new()
		var dq := QuadMesh.new()
		dq.size = Vector2(90.0, 26.0)
		raw_dust.mesh = dq
		raw_dust.material_override = Palette.unshaded(Color(EventView.FOG_COLOR, 0.45))
		raw_dust.position = Vector3(0.0, 13.0, -30.0)
		stage.add_child(raw_dust)

		var raw_hauler := Node3D.new()
		var hb := MeshInstance3D.new()
		var hbox := BoxMesh.new()
		hbox.size = Vector3(3.2, 2.4, 5.4)
		hb.mesh = hbox
		hb.material_override = Palette.striped(Palette.COPPER, Palette.RUST)
		raw_hauler.add_child(hb)
		var hl := MeshInstance3D.new()
		var hs := SphereMesh.new()
		hs.radius = 0.7
		hs.height = 1.4
		hl.mesh = hs
		hl.material_override = Palette.solid(Palette.AMBER, 3.0)
		hl.position = Vector3(0.0, 1.8, 0.0)
		raw_hauler.add_child(hl)
		raw_hauler.position = Vector3(-11.0, 1.3, 4.5)
		raw_hauler.rotation.y = 0.45
		stage.add_child(raw_hauler)

		var raw_cave := MeshInstance3D.new()
		var cb := BoxMesh.new()
		cb.size = Vector3(5.4, 1.0, 4.95)
		raw_cave.mesh = cb
		raw_cave.material_override = Palette.solid(Palette.SANDSTONE.darkened(0.45))
		raw_cave.position = Vector3(-4.0, 3.4, 0.5)
		raw_cave.rotation = Vector3(0.2, 0.7, -0.15)
		stage.add_child(raw_cave)

		var raw_fog := MeshInstance3D.new()
		var fbox := BoxMesh.new()
		fbox.size = Vector3(14.0, 5.0, 14.0)
		raw_fog.mesh = fbox
		raw_fog.material_override = Palette.unshaded(Color(Palette.ARC, 0.28))
		raw_fog.position = Vector3(5.0, 2.5, 0.5)
		stage.add_child(raw_fog)

		var raw_klaxon := MeshInstance3D.new()
		var ks := SphereMesh.new()
		ks.radius = 1.5
		ks.height = 3.0
		raw_klaxon.mesh = ks
		raw_klaxon.material_override = Palette.solid(Palette.AMBER, 3.0)
		raw_klaxon.position = Vector3(13.0, 6.2, 4.5)
		stage.add_child(raw_klaxon)
		return stage

	var ev := EventView.new()
	stage.add_child(ev)
	ev.setup(MockTerrain.new())

	var storm_front := ev._build_storm_front()
	storm_front.position = Vector3(0.0, 3.2, -14.0)
	stage.add_child(storm_front)

	ev._dust_wall.visible = true
	ev._dust_wall.position = Vector3(0.0, 14.0, -34.0)
	ev._dust_wall.scale = Vector3(0.24, 0.45, 0.24)

	var hauler := EventView.build_hauler_rig()
	hauler.position = Vector3(-11.0, 1.35, 4.5)
	hauler.rotation.y = 0.55
	stage.add_child(hauler)

	var relay := EventView.build_relay_tower(Palette.solid(Palette.ARC, 2.4))
	relay.position = Vector3(-17.5, 0.0, -7.5)
	relay.scale = Vector3.ONE * 0.62
	stage.add_child(relay)

	var caves := CaveIns.new()
	stage.add_child(caves)
	var cave_in := CaveInView.new()
	stage.add_child(cave_in)
	cave_in.begin(Vector3(-3.8, 0.0, 0.8), CaveIns.RADIUS_M, CaveIns.WARN_S, 20.0, func(_x: float, _z: float) -> float: return 0.0, Color("a49078"))
	cave_in.advance(0.9)

	var fog := PocketFog.new()
	fog.name = "ShowcaseFog"
	stage.add_child(fog)

	var fleet := Fleet.new()
	stage.add_child(fleet)
	fleet._sites["s"] = {"id": "s", "at": [0.0, 0.0], "yaw_deg": 18.0}
	var cage := fleet._cage({"id": "c", "site": "s", "effect": {"footprint_m": [4.2, 4.2]}}, 0.0)
	cage.position = Vector3(14.5, 0.0, -6.5)
	stage.add_child(cage)

	var zip := fleet._cable(Vector3(5.0, 12.5, -10.5), Vector3(17.5, 5.8, -1.5))
	var trolley := zip.get_node("Trolley") as Node3D
	trolley.position = Vector3(10.8, 9.2, -6.2)
	stage.add_child(zip)

	var flood := Flood.new()
	stage.add_child(flood)
	flood.setup()
	var cycle := FloodCycle.new()
	cycle.phase = FloodCycle.WARNING
	flood.cycle = cycle
	flood.configure({"plane_size": Vector2(18.0, 18.0), "plane_centre": Vector2(13.0, 4.5), "centre": Vector2(13.0, 4.5), "radius": 8.0, "depth": 0.4}, -0.35, Vector3(13.0, -10.5, 4.5))
	flood.render()

	var chunk := TerrainEventView._build_impact_chunk()
	chunk.position = Vector3(-9.5, 6.2, -5.5)
	chunk.rotation = Vector3(0.4, 0.7, -0.3)
	stage.add_child(chunk)
	return stage


func _reset_all() -> void:
	FlashGuard.on = false
	MotionPrefs.reset_for_tests()
	CraftPropMeshes.reset_for_tests()
	EventView.reset_for_tests()
	TerrainEventView.reset_for_tests()
	CaveIns.reset_for_tests()
	PocketFog.reset_for_tests()
	Fleet.reset_for_tests()
	Flood.reset_for_tests()


static func _collect_meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node)
	for child in node.get_children():
		out.append_array(_collect_meshes(child))
	return out


static func _raw_greybox_meshes(node: Node) -> Array[String]:
	var bad: Array[String] = []
	for mi in _collect_meshes(node):
		var m := mi.mesh
		if m is BoxMesh or m is SphereMesh or m is CylinderMesh or m is QuadMesh:
			bad.append("%s:%s" % [mi.name, m.get_class()])
	return bad


static func _has_greybox_checker(node: Node) -> bool:
	for mi in _collect_meshes(node):
		if mi.material_override != null and mi.material_override.has_meta("greybox_checker"):
			return true
	return false


static func _has_binary_fog_step(shader_code: String) -> bool:
	return shader_code.contains("> safe_radius ?")


func _check_event_view() -> void:
	var hauler := EventView.build_hauler_rig()
	var hauler_meshes := _collect_meshes(hauler)
	_t.check("hauler rig is multi-part (>= 5 crafted meshes)", hauler_meshes.size() >= 5, str(hauler_meshes.size()))
	_t.eq("hauler rig has zero raw greybox primitives", _raw_greybox_meshes(hauler), [])
	_t.check("hauler rig has no greybox_checker material", not _has_greybox_checker(hauler))
	hauler.free()

	var relay := EventView.build_relay_tower(Palette.solid(Palette.ARC, 0.3))
	_t.check("relay tower has CoilGlow and >= 3 parts", relay.find_child("CoilGlow", true, false) != null and _collect_meshes(relay).size() >= 3)
	_t.eq("relay tower has zero raw greybox primitives", _raw_greybox_meshes(relay), [])
	relay.free()

	var ev := EventView.new()
	root.add_child(ev)
	ev.setup(MockTerrain.new())
	var dust_wall: Node3D = ev._dust_wall
	var dust_meshes := _collect_meshes(dust_wall)
	_t.check("dust wall uses 3 layered scrolling ribbons", dust_meshes.size() == 3, str(dust_meshes.size()))
	_t.eq("dust wall has zero raw QuadMesh/BoxMesh primitives", _raw_greybox_meshes(dust_wall), [])
	_t.check("dust ribbons use ShaderMaterial", dust_meshes.all(func(m): return m.material_override is ShaderMaterial))

	var storm_front := ev._build_storm_front()
	var front_meshes := _collect_meshes(storm_front)
	_t.check("storm front uses 3 layered surge ribbons", front_meshes.size() == 3, str(front_meshes.size()))
	_t.eq("storm front has zero raw BoxMesh primitives", _raw_greybox_meshes(storm_front), [])
	_t.check("storm front ribbons use ShaderMaterial", front_meshes.all(func(m): return m.material_override is ShaderMaterial))

	var pillar := EventView._pillar(Palette.AMBER)
	_t.eq("sky pillar has zero raw CylinderMesh", _raw_greybox_meshes(pillar), [])
	pillar.free()

	MotionPrefs.reduced_motion = true
	ev._process(0.016)
	_t.check("dust & surge ribbons freeze shader motion under reduced_motion",
		ev._dust_materials.all(func(m): return is_equal_approx(float(m.get_shader_parameter("motion")), 0.0))
		and ev._surge_materials.all(func(m): return is_equal_approx(float(m.get_shader_parameter("motion")), 0.0)))
	MotionPrefs.reduced_motion = false
	ev._process(0.016)
	_t.check("dust & surge ribbons resume shader motion when reduced_motion is off",
		ev._dust_materials.all(func(m): return is_equal_approx(float(m.get_shader_parameter("motion")), 1.0))
		and ev._surge_materials.all(func(m): return is_equal_approx(float(m.get_shader_parameter("motion")), 1.0)))
	storm_front.free()
	ev.free()


func _check_terrain_event_view() -> void:
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var impact_site := {"lead": 3.0, "footprint": [{"centre": Vector2(10.0, 0.0), "radius": 8.0}],
		"ride": {"centre": Vector2(10.0, 0.0), "radius": 10.0, "inner": 3.0}}
	var cave_site := {"lead": 3.0, "footprint": [{"centre": Vector2(-10.0, 0.0), "radius": 6.0}],
		"ride": {"centre": Vector2(-10.0, 0.0), "radius": 8.0, "inner": 2.0}}
	var dir := MockDirector.new()
	dir.terrain = [
		TerrainEvent.new("impact", impact_site, 0.5, 14.0, flat),
		TerrainEvent.new("cave_in", cave_site, 0.5, 14.0, flat),
	]
	var view := TerrainEventView.new()
	root.add_child(view)
	view.setup(flat)
	view.rebuild(dir)
	_t.eq("terrain event view has zero raw greybox primitives", _raw_greybox_meshes(view), [])
	_t.check("impact telegraph has multi-part meteor chunk", view.find_child("ImpactMeteorChunk", true, false) != null
		and _collect_meshes(view.find_child("ImpactMeteorChunk", true, false)).size() >= 2)
	_t.check("cave-in telegraph has faceted grit shards", view.find_child("CaveGrit_0", true, false) != null)
	view.free()


func _check_cave_ins() -> void:
	_t.near("cave_ins RADIUS_M invariant", CaveIns.RADIUS_M, 4.5, 0.0001)
	_t.near("cave_ins WARN_S invariant", CaveIns.WARN_S, 1.2, 0.0001)
	_t.eq("cave_ins DAMAGE invariant", CaveIns.DAMAGE, 6)
	_t.near("cave_ins GAP_S invariant", CaveIns.GAP_S, 4.0, 0.0001)
	_t.eq("cave_ins MAX_LIVE invariant", CaveIns.MAX_LIVE, 1)

	_check_cave_in_view(CaveIns.WARN_S)


# The hills under a cave-in are as steep as a park's floor gets, so that "over the ground" means the ground at that place.
static func _slope(x: float, _z: float) -> float:
	return 40.0 + x * 0.2


# One cave-in from the warning to its last dust: the highest and the lowest point it draws over the ground, per tick.
func _watch(roof_y: float, hz: float) -> Array[Dictionary]:
	var view: Node3D = _view_script().new()
	root.add_child(view)
	view.begin(Vector3(0.0, _slope(0.0, 0.0), 0.0), CaveIns.RADIUS_M, CaveIns.WARN_S, roof_y, _slope, Color("a49078"))
	var out: Array[Dictionary] = []
	for i in int(4.0 * hz):
		view.advance(1.0 / hz)
		if not view.busy():
			break
		var row := {"at": float(i + 1) / hz, "top": -INF, "stones": 0, "dust": 0, "dust_top": -INF, "stone_top": -INF, "spots": [], "all": view.extent()}
		for part: MeshInstance3D in _collect_meshes(view):
			if not part.visible:
				continue
			var box: AABB = part.transform * part.mesh.get_aabb()
			var over: float = box.end.y - _slope(box.get_center().x, 0.0)
			row.top = maxf(row.top, over)
			var kind := "dust" if part.name.begins_with("CaveInDust") else "stone"
			row[kind + "_top"] = maxf(row[kind + "_top"], over)
			row["dust" if kind == "dust" else "stones"] += 1
			row.spots.append(part.position)
		out.append(row)
	view.free()
	return out


# PLANT --plant-sky -> [open sky: no stone shows before the floor breaks]: under open sky the stones come from above after all
# PLANT --plant-thrown -> [open sky: they rise about as high as the ball]: they are thrown twice as high
# PLANT --plant-roof -> [rock 4 m up: the stones start below it], [rock 7 m up: the stones start below it]: under rock the drop no longer asks how low the rock is
func _view_script() -> GDScript:
	var module: GDScript = CaveInView
	var code := module.source_code
	for plant: Array in [["--plant-sky", "	_under_rock = is_finite(roof_y)", "	_under_rock = true"],
			["--plant-thrown", "const THROW_TOP_M := 2.0", "const THROW_TOP_M := 4.0"],
			["--plant-roof", "minf(at.y + DROP_M, roof_y - UNDER_ROCK_M)", "at.y + DROP_M"]]:
		if plant[0] in OS.get_cmdline_user_args():
			_t.eq("the plant finds its line", code.count(plant[1]), 1)
			code = code.replace(plant[1], plant[2])
	if code == module.source_code:
		return module
	var kind := GDScript.new()
	kind.source_code = code
	kind.reload()
	return kind


func _check_cave_in_view(warn: float) -> void:
	var floor_y := _slope(0.0, 0.0)
	var open := _watch(INF, 60.0)
	_t.check("open sky: nothing of a cave-in is ever 3 m over the ground", open.all(func(r): return r.top < 3.0 and r.all.end.y - floor_y < 3.0 + 0.2 * CaveIns.RADIUS_M),
			"%.2f m" % open.map(func(r): return r.top).max())
	_t.check("open sky: no stone shows before the floor breaks", open.all(func(r): return r.at > warn - 0.001 or r.stones == 0))
	_t.check("open sky: dust seeps out before it", open.any(func(r): return r.at < warn - 0.2 and r.dust > 0))
	_t.check("open sky: all the stones come up", open.any(func(r): return r.stones >= 6), str(open.map(func(r): return r.stones).max()))
	_t.check("open sky: they rise about as high as the ball", absf(open.map(func(r): return r.stone_top).max() - 2.0) < 0.6, "%.2f m" % open.map(func(r): return r.stone_top).max())

	for air: float in [40.0, 7.0, 4.0]:
		var roofed := _watch(floor_y + air, 60.0)
		_t.check("rock %d m up: the stones start below it" % int(air), roofed[0].stones >= 6 and roofed.all(func(r): return r.all.end.y < floor_y + air),
				"%.2f m" % (roofed[0].all.end.y - floor_y))
		_t.check("rock %d m up: they come down from above" % int(air), roofed[0].stone_top > roofed[int(warn * 60.0)].stone_top + 1.0)
		_t.check("rock %d m up: no dust before they land" % int(air), roofed.all(func(r): return r.at >= warn - 0.001 or r.dust == 0) and roofed.any(func(r): return r.dust > 0))

	for rows: Array in [open, _watch(floor_y + 40.0, 60.0)]:
		_t.check("the dust stays under 1.5 m", rows.all(func(r): return r.dust_top < 1.5), "%.2f m" % rows.map(func(r): return r.dust_top).max())
		_t.check("all of it is gone 1.5 s after the hit", rows[-1].at < warn + 1.5 + 0.001, "%.2f s" % rows[-1].at)
	var fast := _watch(INF, 120.0)
	# A piece may come or go one tick apart. Whenever both show the same number of pieces, they show them in the same places.
	var alike := 0
	var apart := 0.0
	for i in mini(open.size(), fast.size() / 2):
		var twin: Dictionary = fast[2 * i + 1]
		if twin.spots.size() == open[i].spots.size():
			alike += 1
			for k in twin.spots.size():
				apart = maxf(apart, twin.spots[k].distance_to(open[i].spots[k]))
	_t.check("the same at 120 ticks a second", absf(fast[-1].at - open[-1].at) < 0.02 and alike > open.size() * 0.9 and apart < 0.01,
			"%d of %d ticks alike, %.4f m apart, ends at %.3f and %.3f s" % [alike, open.size(), apart, open[-1].at, fast[-1].at])

	MotionPrefs.reduced_motion = true
	var calm := _watch(INF, 60.0)
	_t.check("reduced motion: the dust stands still", _dust_moves(calm, warn) < 0.001 and _dust_moves(open, warn) > 0.001)
	MotionPrefs.reduced_motion = false

	var warm := CaveIns.warm_materials()
	var view := CaveInView.new()
	var dusty := _collect_meshes(view).filter(func(m): return m.name.begins_with("CaveInDust"))
	_t.check("the warm-up knows the dust it draws", not dusty.is_empty() and dusty.all(func(m): return m.material_override in warm))
	_t.eq("cave-in has zero raw BoxMesh primitives", _raw_greybox_meshes(view), [])
	view.free()


# How far the dust drifts from one tick to the next after all the clouds are out.
func _dust_moves(rows: Array[Dictionary], warn: float) -> float:
	var most := 0.0
	var late := rows.filter(func(r): return r.stones == 0 and r.at > warn + 0.95)
	for i in range(1, late.size()):
		if late[i].spots.size() == late[i - 1].spots.size():
			for k in late[i].spots.size():
				most = maxf(most, late[i].spots[k].distance_to(late[i - 1].spots[k]))
	return most


func _check_pocket_fog() -> void:
	var fog := PocketFog.new()
	root.add_child(fog)
	fog.setup(Vector3.ZERO, Vector3(30.0, 8.0, 30.0), 6.0, 12.0, 42)
	_t.eq("pocket fog has zero raw BoxMesh primitives", _raw_greybox_meshes(fog), [])
	_t.check("pocket fog uses ShaderMaterial with soft smoothstep rim",
		fog._material != null and fog._material.shader != null
		and fog._material.shader.code.contains("smoothstep")
		and not _has_binary_fog_step(fog._material.shader.code))
	fog.begin(2)
	MotionPrefs.reduced_motion = true
	fog.advance(0.016, Vector3.ZERO)
	_t.near("pocket fog freezes drift under reduced_motion", float(fog._material.get_shader_parameter("motion")), 0.0, 0.001)
	MotionPrefs.reduced_motion = false
	fog.advance(0.016, Vector3.ZERO)
	_t.near("pocket fog resumes drift when reduced_motion is off", float(fog._material.get_shader_parameter("motion")), 1.0, 0.001)
	fog.active = true
	_t.near("pocket fog safe zone deals 0 damage inside safe_radius", fog.damage_at(Vector3(3.0, 1.0, 0.0)), 0.0, 0.001)
	_t.near("pocket fog hazard zone deals exact damage outside safe_radius", fog.damage_at(Vector3(10.0, 1.0, 0.0)), 12.0, 0.001)
	fog.stop()
	fog.free()


func _check_fleet() -> void:
	var trolley := Fleet.build_trolley_rig()
	_t.eq("fleet trolley keeps Trolley name", trolley.name, "Trolley")
	_t.check("fleet trolley is multi-part (>= 4 meshes)", _collect_meshes(trolley).size() >= 4)
	_t.eq("fleet trolley has zero raw BoxMesh primitives", _raw_greybox_meshes(trolley), [])
	trolley.free()

	var fleet := Fleet.new()
	fleet._sites["test_site"] = {"id": "test_site", "at": [0.0, 0.0], "yaw_deg": 0.0}
	var row := {"id": "r1", "site": "test_site", "effect": {"footprint_m": [6.0, 6.0]}}
	var cage := fleet._cage(row, 0.0)
	_t.eq("fleet lift cage keeps Cage name", cage.name, "Cage")
	_t.eq("fleet lift cage has zero raw BoxMesh primitives", _raw_greybox_meshes(cage), [])
	cage.free()

	var zip := fleet._cable(Vector3(-40.0, 28.0, 0.0), Vector3(0.0, 2.5, 0.0))
	_t.check("zipline keeps Cable and Trolley child names", zip.get_node_or_null("Cable") != null and zip.get_node_or_null("Trolley") != null)
	_t.eq("zipline cable & trolley have zero raw BoxMesh primitives", _raw_greybox_meshes(zip), [])
	zip.free()
	fleet.free()


func _check_flood() -> void:
	_t.near("flood DRAG invariant", Flood.DRAG, 2.6, 0.0001)
	_t.near("flood CURRENT invariant", Flood.CURRENT, 6.0, 0.0001)
	_t.near("flood LIFT invariant", Flood.LIFT, 12.0, 0.0001)
	_t.near("flood WET_DEPTH invariant", Flood.WET_DEPTH, 2.5, 0.0001)

	var flood := Flood.new()
	root.add_child(flood)
	flood.setup()
	var cycle := FloodCycle.new()
	cycle.phase = FloodCycle.WARNING
	flood.cycle = cycle
	flood.configure({"plane_size": Vector2(40.0, 40.0), "plane_centre": Vector2.ZERO, "centre": Vector2.ZERO, "radius": 20.0, "depth": 4.0}, 0.0, Vector3.ZERO)
	var bulb := flood.get_node_or_null("KlaxonBulb") as MeshInstance3D
	_t.check("flood keeps KlaxonBulb with crafted ArrayMesh (not SphereMesh)", bulb != null and bulb.mesh is ArrayMesh)
	_t.check("flood KlaxonBulb has caged KlaxonHousing and KlaxonBeam",
		bulb.get_node_or_null("KlaxonHousing") != null and bulb.get_node_or_null("KlaxonBeam") != null)
	_t.eq("flood klaxon assembly has zero raw SphereMesh/CylinderMesh", _raw_greybox_meshes(bulb), [])

	MotionPrefs.reduced_motion = true
	flood.render()
	var beam := bulb.get_node("KlaxonBeam") as MeshInstance3D
	_t.check("flood klaxon beam is visible during WARNING", beam.visible)
	var rot_a := beam.rotation.y
	flood.render()
	_t.near("flood klaxon beam holds steady under reduced_motion", beam.rotation.y, rot_a, 0.0001)
	MotionPrefs.reduced_motion = false

	FlashGuard.on = false
	var peak_unfiltered := FlashGuard.spike(0.18, 0.62)
	FlashGuard.on = true
	var peak_guarded := FlashGuard.spike(0.18, 0.62)
	_t.check("flood warning beam FlashGuard dampens intensity", peak_guarded < peak_unfiltered)
	FlashGuard.on = false
	flood.free()


func _check_planted_greybox_traps() -> void:
	var planted_storm := MeshInstance3D.new()
	planted_storm.name = "PlantedStormBox"
	var box := BoxMesh.new()
	box.size = Vector3(34.0, 5.0, 3.0)
	planted_storm.mesh = box
	_t.check("planted trap: raw BoxMesh storm front is detected", not _raw_greybox_meshes(planted_storm).is_empty())
	planted_storm.free()

	var planted_bulb := MeshInstance3D.new()
	planted_bulb.name = "PlantedKlaxonSphere"
	planted_bulb.mesh = SphereMesh.new()
	_t.check("planted trap: raw SphereMesh klaxon bulb is detected", not _raw_greybox_meshes(planted_bulb).is_empty())
	planted_bulb.free()

	var planted_dust := MeshInstance3D.new()
	planted_dust.name = "PlantedDustQuad"
	planted_dust.mesh = QuadMesh.new()
	_t.check("planted trap: raw QuadMesh dust wall is detected", not _raw_greybox_meshes(planted_dust).is_empty())
	planted_dust.free()

	var legacy_fog := "ALPHA = length(world_at.xz - safe_at) > safe_radius ? tint.a : 0.0;"
	_t.check("planted trap: binary step fog shader is detected", _has_binary_fog_step(legacy_fog))
