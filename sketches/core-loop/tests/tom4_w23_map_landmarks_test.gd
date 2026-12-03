extends SceneTree

const T := preload("res://tests/support/t.gd")
const Palette := preload("res://src/core/palette.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const StageMap := preload("res://src/world/stage_map.gd")
const MapGorge := preload("res://src/world/map_gorge.gd")
const MapReach := preload("res://src/world/map_reach.gd")
const LandmarkProxy := preload("res://src/presentation/landmark_proxy.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")

const PROXY_KINDS := ["dam", "penstock_tower", "headframe", "sinkhole", "sky_island", "spire"]

var _t := T.new("tom4_w23_map_landmarks_test")


func _initialize() -> void:
	_run.call_deferred()


func _capture_dir() -> String:
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i] == "--capture-out":
			return args[i + 1]
	return ""


func _run() -> void:
	StageMap.reset_for_tests()
	LandmarkProxy.reset_for_tests()
	CraftPropMeshes.reset_for_tests()
	FlashGuard.on = false

	_check_gorge_landmarks()
	_check_reach_landmarks()
	_check_stage_map_grapple_post()
	_check_landmark_proxies()
	_check_flash_guard_and_resets()
	_check_planted_greybox_trap()

	var out_dir := _capture_dir()
	if out_dir != "":
		await _render_showcase_stills(out_dir)

	FlashGuard.on = false
	StageMap.reset_for_tests()
	LandmarkProxy.reset_for_tests()
	CraftPropMeshes.reset_for_tests()
	quit(_t.verdict())


func _find_raw_primitives(node: Node, allow_colliding_boxes := false) -> Array[String]:
	var raw: Array[String] = []
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var view := mi as MeshInstance3D
		if view.mesh is SphereMesh or view.mesh is TorusMesh or view.mesh is CylinderMesh:
			raw.append("%s:%s" % [view.name, view.mesh.get_class()])
		elif view.mesh is BoxMesh:
			if allow_colliding_boxes and view.get_parent() is StaticBody3D:
				continue
			raw.append("%s:%s" % [view.name, view.mesh.get_class()])
	return raw


func _verify_array_mesh_topology(label: String, mesh: Mesh) -> void:
	_t.check("%s is ArrayMesh" % label, mesh is ArrayMesh and mesh.get_surface_count() >= 1,
		str(mesh.get_class()) if mesh != null else "null")
	if not (mesh is ArrayMesh) or mesh.get_surface_count() == 0:
		return
	var arr := (mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bad_norm := 0
	var zero_area := 0
	var i := 0
	while i + 2 < verts.size():
		var a := verts[i]
		var b := verts[i + 1]
		var c := verts[i + 2]
		var n := norms[i]
		if not n.is_finite() or absf(n.length() - 1.0) > 0.03:
			bad_norm += 1
		if (b - a).cross(c - a).length() < 1e-7:
			zero_area += 1
		i += 3
	_t.check("%s has valid outward faceted topology" % label,
		verts.size() >= 12 and verts.size() % 3 == 0 and norms.size() == verts.size()
		and uvs.size() == verts.size() and bad_norm == 0 and zero_area == 0,
		"verts=%d bad_norm=%d zero_area=%d" % [verts.size(), bad_norm, zero_area])


func _check_gorge_landmarks() -> void:
	var gorge := MapGorge.new()
	var holder := Node3D.new()
	root.add_child(holder)
	var ground := func(x: float, z: float, offset := 0.0) -> Vector3:
		return Vector3(x, float(gorge.sample(x, z)[0]) + offset, z)
	gorge.build_props(holder, ground)

	var raw := _find_raw_primitives(holder, true)
	_t.eq("MapGorge has zero raw visual primitives", raw, [])

	for expected_name in [
		"ControlHouseCornice", "ControlHouseClerestory",
		"TowerBeaconCage", "TowerBeaconCore",
		"CrownDishUnderTruss", "ReactorVentHousing", "ReactorVentSeam",
	]:
		var node := holder.find_child(expected_name, true, false) as MeshInstance3D
		_t.check("MapGorge builds %s" % expected_name, node != null)
		if node != null:
			_verify_array_mesh_topology("MapGorge." + expected_name, node.mesh)

	var channels := holder.find_children("PillarSeamChannel_*", "MeshInstance3D", true, false)
	var glows := holder.find_children("PillarSeamGlow_*", "MeshInstance3D", true, false)
	_t.eq("MapGorge builds 16 Old Works seam channels", channels.size(), 16)
	_t.eq("MapGorge builds 16 Old Works seam glows", glows.size(), 16)

	var pillars := holder.find_children("MonolithPillarMesh", "MeshInstance3D", true, false)
	_t.eq("MapGorge builds 4 faceted monolith pillars", pillars.size(), 4)
	var radii: Array[float] = []
	for p in pillars:
		var body := p.get_parent() as StaticBody3D
		_t.check("pillar collider stays StaticBody3D", body != null)
		if body != null:
			var col := body.get_child(0) as CollisionShape3D
			_t.check("pillar collider stays CylinderShape3D", col != null and col.shape is CylinderShape3D)
			if col != null and col.shape is CylinderShape3D:
				radii.append((col.shape as CylinderShape3D).radius)
	radii.sort()
	_t.eq("MapGorge pillar collider radii preserved", radii, [4.0, 5.0, 5.0, 8.0])

	var chunk := holder.find_child("ImpactChunk", true, false) as Node3D
	_t.check("ImpactChunk carries crafted seam channel and glow",
		chunk != null and chunk.get_node_or_null("ImpactChunkSeamChannel") is MeshInstance3D
		and chunk.get_node_or_null("ImpactChunkSeamGlow") is MeshInstance3D)
	if chunk != null:
		_t.check("ImpactChunk starts hidden", not chunk.visible)
		gorge.apply_swap("impact", true)
		_t.check("ImpactChunk reveals on swap", chunk.visible)
		gorge.apply_swap("impact", false)
		_t.check("ImpactChunk re-parks on reset", not chunk.visible)

	var lights := holder.find_children("*", "OmniLight3D", true, false)
	_t.eq("MapGorge preserves single landmark OmniLight3D", lights.size(), 1)
	holder.free()


func _check_reach_landmarks() -> void:
	var reach := MapReach.new()
	var holder := Node3D.new()
	root.add_child(holder)
	var ground := func(x: float, z: float, offset := 0.0) -> Vector3:
		return Vector3(x, float(reach.sample(x, z)[0]) + offset, z)
	reach.build_props(holder, ground)

	var raw := _find_raw_primitives(holder, true)
	_t.eq("MapReach has zero raw visual primitives", raw, [])

	var bezel := holder.find_child("SpawnSeamBezel", true, false) as MeshInstance3D
	var seam := holder.find_child("SpawnSeamGlow", true, false) as MeshInstance3D
	_t.check("MapReach builds crafted SpawnSeamBezel and SpawnSeamGlow", bezel != null and seam != null)
	if bezel != null:
		_verify_array_mesh_topology("MapReach.SpawnSeamBezel", bezel.mesh)
	if seam != null:
		_verify_array_mesh_topology("MapReach.SpawnSeamGlow", seam.mesh)
		var mat := seam.material_override as StandardMaterial3D
		_t.check("SpawnSeamGlow retains ANCIENT emission",
			mat != null and mat.albedo_color == MapReach.ANCIENT and mat.emission_enabled)

	var cage := holder.find_child("TowerBeaconCage", true, false) as MeshInstance3D
	var core := holder.find_child("TowerBeaconCore", true, false) as MeshInstance3D
	_t.check("MapReach builds framed tower beacon crown", cage != null and core != null)
	if cage != null:
		_verify_array_mesh_topology("MapReach.TowerBeaconCage", cage.mesh)
	if core != null:
		_verify_array_mesh_topology("MapReach.TowerBeaconCore", core.mesh)

	var caps := holder.find_children("GrappleCapLens*", "MeshInstance3D", true, false)
	var frames := holder.find_children("GrappleCapFrame*", "MeshInstance3D", true, false)
	_t.eq("MapReach builds framed beacon cap for every grapple post", caps.size(), MapReach.POSTS.size())
	_t.eq("MapReach builds beacon cage frame for every grapple post", frames.size(), MapReach.POSTS.size())
	holder.free()


func _check_stage_map_grapple_post() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	StageMap.grapple_post(holder, Vector3(0.0, 2.0, 0.0), 20.0)
	_t.eq("grapple_post has zero raw primitives", _find_raw_primitives(holder, false), [])
	var body := holder.get_child(0) as StaticBody3D
	_t.check("grapple_post preserves StaticBody3D collider", body != null and body.get_child(0) is CollisionShape3D)
	if body != null and body.get_child(0) is CollisionShape3D:
		var shape := (body.get_child(0) as CollisionShape3D).shape as CylinderShape3D
		_t.check("grapple_post collider radius=0.9 height=20.0",
			shape != null and is_equal_approx(shape.radius, 0.9) and is_equal_approx(shape.height, 20.0))
	for name in ["GrappleMastMesh", "GrappleCapFrame", "GrappleCapLens"]:
		var node := holder.find_child(name, true, false) as MeshInstance3D
		_t.check("grapple_post builds %s" % name, node != null)
		if node != null:
			_verify_array_mesh_topology("StageMap." + name, node.mesh)
	holder.free()


func _check_landmark_proxies() -> void:
	var ground := func(_x: float, _z: float) -> float: return -100.0
	for kind in PROXY_KINDS:
		var holder := Node3D.new()
		root.add_child(holder)
		var count := LandmarkProxy.build(kind, holder, Transform3D.IDENTITY, ground, -120.0)
		_t.check("LandmarkProxy.%s adds children" % kind, count >= 3, "count=%d" % count)
		_t.eq("LandmarkProxy.%s adds zero colliders" % kind,
			holder.find_children("*", "CollisionObject3D", true, false).size()
			+ holder.find_children("*", "CollisionShape3D", true, false).size(), 0)
		_t.eq("LandmarkProxy.%s has zero raw primitives" % kind, _find_raw_primitives(holder, false), [])
		for mi in holder.find_children("*", "MeshInstance3D", true, false):
			_verify_array_mesh_topology("LandmarkProxy.%s.%s" % [kind, mi.name], (mi as MeshInstance3D).mesh)
		if kind == "headframe":
			_t.eq("headframe keeps 6 ground-reaching legs",
				holder.find_children("*Leg*", "MeshInstance3D", false, false).size(), 6)
		elif kind == "spire":
			var lower := holder.get_node_or_null("LowerShaft") as MeshInstance3D
			_t.check("spire LowerShaft preserves 30m waist to y=60",
				lower != null and lower.position.y + lower.mesh.get_aabb().end.y >= 59.9)
		holder.free()


func _check_flash_guard_and_resets() -> void:
	var m_before := StageMap.crafted_beacon_core_mesh(1.12)
	StageMap.reset_for_tests()
	var m_after := StageMap.crafted_beacon_core_mesh(1.12)
	_t.check("StageMap.reset_for_tests clears mesh cache", m_before != m_after)

	FlashGuard.on = false
	LandmarkProxy.reset_for_tests()
	var mat_normal := LandmarkProxy._material(Palette.ANCIENT, true)
	FlashGuard.on = true
	LandmarkProxy.reset_for_tests()
	var mat_guarded := LandmarkProxy._material(Palette.ANCIENT, true)
	_t.check("LandmarkProxy emissive obeys FlashGuard dampening",
		mat_guarded.emission_energy_multiplier < mat_normal.emission_energy_multiplier,
		"normal=%.2f guarded=%.2f" % [mat_normal.emission_energy_multiplier, mat_guarded.emission_energy_multiplier])
	FlashGuard.on = false


func _check_planted_greybox_trap() -> void:
	var trap := Node3D.new()
	var bad_bulb := MeshInstance3D.new()
	bad_bulb.name = "PlantedGreyboxBulb"
	bad_bulb.mesh = SphereMesh.new()
	trap.add_child(bad_bulb)
	var bad_seam := MeshInstance3D.new()
	bad_seam.name = "PlantedGreyboxSeam"
	bad_seam.mesh = BoxMesh.new()
	trap.add_child(bad_seam)
	var caught := _find_raw_primitives(trap, true)
	_t.eq("planted greybox trap catches raw SphereMesh and BoxMesh", caught.size(), 2)
	trap.free()


func _render_showcase_stills(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var stage := Node3D.new()
	root.add_child(stage)

	var env_node := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("36424a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d8d2c4")
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_node.environment = env
	stage.add_child(env_node)

	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff0d8")
	sun.light_energy = 1.75
	sun.rotation_degrees = Vector3(-34.0, 32.0, 0.0)
	stage.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color("a4c8d8")
	fill.light_energy = 0.75
	fill.rotation_degrees = Vector3(-16.0, -145.0, 0.0)
	stage.add_child(fill)

	var cam := Camera3D.new()
	cam.fov = 46.0
	cam.far = 2000.0
	stage.add_child(cam)
	cam.make_current()

	# Shot 1: Gorge & Reach architectural craft showcase
	var gorge_show := Node3D.new()
	stage.add_child(gorge_show)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = StageMap.crafted_box_mesh(Vector3(110.0, 0.8, 84.0), 0.1)
	floor_mesh.material_override = CraftPropMeshes.weathered_material(Palette.SANDSTONE.lerp(Palette.CHARCOAL, 0.35), 0.88, 0.08, 0.0, "showcase_floor")
	floor_mesh.position = Vector3(0.0, -0.4, 0.0)
	gorge_show.add_child(floor_mesh)

	var pillar_mat := CraftPropMeshes.weathered_material(Palette.VERDIGRIS.lerp(Palette.CHARCOAL, 0.15), 0.68, 0.28, 0.0, "show_pillar")
	var band_mat := CraftPropMeshes.weathered_material(Palette.RUST, 0.64, 0.38, 0.0, "show_band")
	var conduit_mat := CraftPropMeshes.weathered_material(Palette.COPPER, 0.56, 0.44, 0.0, "show_conduit")
	var light_mat := Palette.solid(MapGorge.ANCIENT, 2.4)
	var gorge := MapGorge.new()
	MapGorge._crafted_pillar_body(gorge_show, 4.0, 24.0, Vector3(-18.0, 12.0, -6.0), pillar_mat)
	gorge._seams(gorge_show, Vector3(-18.0, 0.0, -6.0), 4.0, 24.0, light_mat)
	MapGorge._ring(gorge_show, Vector3(-18.0, 14.0, -6.0), 5.2, band_mat)
	MapGorge._visual_cylinder(gorge_show, 0.65, 20.0, Vector3(-13.4, 10.0, -6.0), conduit_mat)
	MapGorge._tower_beacon(gorge_show, Vector3(-18.0, 27.2, -6.0), pillar_mat, conduit_mat, band_mat)

	MapGorge._control_house_trim(gorge_show, Vector3(10.0, 0.0, -10.0))
	StageMap.box(gorge_show, Vector3(18.0, 10.0, 12.0), Vector3(10.0, 4.5, -10.0),
		StageMap.dressed_surface(Palette.VERDIGRIS, 0, Vector3(18.0, 10.0, 12.0)))

	gorge._reactor_vent(gorge_show, func(_x: float, _z: float, _o := 0.0) -> Vector3: return Vector3(0.0, 0.0, 5.0), pillar_mat, light_mat)
	StageMap.grapple_post(gorge_show, Vector3(-7.0, 0.0, 9.0), 11.0)
	var dish_under := MeshInstance3D.new()
	dish_under.mesh = MapGorge._dish_under_truss_mesh()
	dish_under.material_override = pillar_mat
	dish_under.position = Vector3(18.0, 13.0, 7.0)
	dish_under.scale = Vector3.ONE * 0.45
	gorge_show.add_child(dish_under)
	var spawn_bezel := MeshInstance3D.new()
	spawn_bezel.mesh = MapReach._spawn_seam_bezel_mesh()
	spawn_bezel.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL, 0.68, 0.35, 0.0, "show_bezel")
	spawn_bezel.position = Vector3(-14.0, 0.08, 12.0)
	gorge_show.add_child(spawn_bezel)
	var spawn_glow := MeshInstance3D.new()
	spawn_glow.mesh = MapReach._spawn_seam_glow_mesh()
	spawn_glow.material_override = CraftPropMeshes.weathered_material(MapReach.ANCIENT, 0.32, 0.08, 1.4, "show_glow", false)
	spawn_glow.position = Vector3(-14.0, 0.10, 12.0)
	gorge_show.add_child(spawn_glow)

	cam.look_at_from_position(Vector3(-2.0, 24.0, 46.0), Vector3(-1.0, 12.0, -2.0), Vector3.UP)
	await _snap_resolutions(out_dir, "gorge_reach_landmarks")
	gorge_show.free()

	# Shot 2: World 2 & 3 Landmark Proxies showcase
	var proxy_show := Node3D.new()
	stage.add_child(proxy_show)
	var specs := [
		{"kind": "headframe", "pos": Vector3(-34.0, 2.0, 0.0), "scale": 0.16, "ground": func(_x: float, _z: float) -> float: return 0.0},
		{"kind": "sinkhole", "pos": Vector3(-10.0, 14.0, 0.0), "scale": 0.085, "ground": Callable()},
		{"kind": "sky_island", "pos": Vector3(14.0, 4.0, 0.0), "scale": 0.08, "ground": Callable()},
		{"kind": "spire", "pos": Vector3(36.0, 0.0, 0.0), "scale": 0.085, "ground": Callable()},
	]
	for spec in specs:
		var holder := Node3D.new()
		holder.position = spec["pos"]
		holder.scale = Vector3.ONE * float(spec["scale"])
		proxy_show.add_child(holder)
		LandmarkProxy.build(spec["kind"], holder, Transform3D.IDENTITY, spec["ground"], -140.0)

	cam.look_at_from_position(Vector3(1.0, 22.0, 62.0), Vector3(1.0, 14.0, 0.0), Vector3.UP)
	await _snap_resolutions(out_dir, "w23_landmark_proxies")
	proxy_show.free()

	# Shot 3: Planted negative-control raw greybox primitives (for blind verifier)
	var control_show := Node3D.new()
	stage.add_child(control_show)
	var raw_mat := StandardMaterial3D.new()
	raw_mat.albedo_color = Color("8a8a8a")
	raw_mat.roughness = 0.9
	for i in 4:
		var m := MeshInstance3D.new()
		if i % 2 == 0:
			var b := BoxMesh.new()
			b.size = Vector3(8.0, 14.0, 8.0)
			m.mesh = b
		else:
			var s := SphereMesh.new()
			s.radius = 5.5
			s.height = 11.0
			m.mesh = s
		m.material_override = raw_mat
		m.position = Vector3(-24.0 + i * 16.0, 8.0, 0.0)
		control_show.add_child(m)
	cam.look_at_from_position(Vector3(0.0, 18.0, 44.0), Vector3(0.0, 8.0, 0.0), Vector3.UP)
	await _snap_resolutions(out_dir, "planted_control")
	control_show.free()
	stage.free()


func _capture_tag() -> String:
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i] == "--capture-tag":
			return args[i + 1]
	return "1080p"


func _snap_resolutions(out_dir: String, prefix: String) -> void:
	for _i in 6:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(out_dir.path_join("%s_%s.png" % [prefix, _capture_tag()]))
