extends SceneTree
## Showcase capture for World 1 Flume barge yard kit (real Flume daylight, 2 m ball beside each piece).
## Usage:
##   godot --path sketches/core-loop -s tools/capture_flume_yard_showcase.gd -- --out=<dir> [--batch=a|b|all]
##
## Captures:
##   - batch=a (priority 6 pieces): bollard, rope, rope_end, rope_heap, mooring_eye, bank_rib
##   - batch=b (barges + stores + wasteway + yard scene): barge_lit, barge_split, crate, drum, wasteway_log, scene
##
## Every piece captured at 5 m, 30 m, 150 m (or scaled so tall objects frame cleanly) with 2 m ball beside it;
## broken states placed beside whole ones!

const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const SIZE := Vector2i(960, 540)

var _out := ""
var _batch := "all"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--batch="):
			_batch = arg.trim_prefix("--batch=")
	if _out.is_empty():
		printerr("capture_flume_yard_showcase: missing -- --out=<dir>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	root.size = SIZE
	root.content_scale_size = SIZE
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_run.call_deferred()


func _make_mat_for(mat_name: String) -> Material:
	var n := mat_name.to_lower()
	if n == "mooring_rope":
		return SpillwayScenery.w1_rope_material()
	if n == "lamp":
		var lm := StandardMaterial3D.new()
		lm.resource_name = "yard_lamp"
		lm.vertex_color_use_as_albedo = true
		lm.albedo_color = Color(1.0, 0.84, 0.44)
		lm.emission_enabled = true
		lm.emission = Color(1.0, 0.72, 0.28)
		lm.emission_energy_multiplier = 3.2
		lm.roughness = 0.22
		return lm
	if SpillwayScenery.W1_PBR_SETS.has(n):
		return SpillwayScenery.w1_pbr_material(n)
	return SpillwayScenery.w1_pbr_material("timber")


func _load_glb(res_path: String) -> Node3D:
	if not ResourceLoader.exists(res_path):
		printerr("MISSING GLB: ", res_path)
		return null
	var packed := load(res_path) as PackedScene
	if packed == null:
		printerr("FAILED LOAD: ", res_path)
		return null
	var inst := packed.instantiate() as Node3D
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var orig := mi.mesh.surface_get_material(s)
			var mname := orig.resource_name if orig != null else "timber"
			mi.set_surface_override_material(s, _make_mat_for(mname))
	return inst


func _make_ball() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 24
	sph.rings = 16
	mi.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.92, 0.40, 0.16)
	mat.roughness = 0.32
	mat.metallic = 0.45
	mi.material_override = mat
	mi.position = Vector3(0.0, 1.0, 0.0)
	return mi


func _setup_world() -> Camera3D:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	# Bright Flume canyon daylight (warm noon sun, crisp azure sky)
	sky_mat.sky_top_color = Color(0.32, 0.56, 0.84)
	sky_mat.sky_horizon_color = Color(0.76, 0.82, 0.86)
	sky_mat.ground_bottom_color = Color(0.32, 0.27, 0.22)
	sky_mat.ground_horizon_color = Color(0.62, 0.56, 0.48)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.18
	world_env.environment = env
	root.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.65
	sun.shadow_enabled = true
	root.add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24.0, -145.0, 0.0)
	fill.light_color = Color(0.68, 0.80, 0.95)
	fill.light_energy = 0.45
	fill.shadow_enabled = false
	root.add_child(fill)

	# Dry riverbed yard floor
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400.0, 400.0)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.46, 0.41, 0.35)
	gm.roughness = 0.96
	ground.material_override = gm
	root.add_child(ground)

	var cam := Camera3D.new()
	cam.near = 0.2
	cam.far = 500.0
	cam.fov = 52.0
	root.add_child(cam)
	cam.make_current()
	return cam


func _shot(cam: Camera3D, eye: Vector3, target: Vector3, file_name: String) -> void:
	cam.global_position = eye
	cam.look_at(target, Vector3.UP)
	for i in 12:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(_out.path_join(file_name))
	print("SHOT ", file_name)


func _clear_stage(stage: Node3D) -> void:
	for c in stage.get_children():
		stage.remove_child(c)
		c.queue_free()


func _add_piece(stage: Node3D, glb: String, pos: Vector3, rot_y := 0.0) -> Node3D:
	var n := _load_glb("res://assets/models/world_one/" + glb + ".glb")
	if n != null:
		n.position = pos
		n.rotation.y = rot_y
		stage.add_child(n)
	return n


func _run() -> void:
	var cam := _setup_world()
	var stage := Node3D.new()
	root.add_child(stage)

	if _batch == "a" or _batch == "all":
		# 1. Bollard (5m, 30m, 150m)
		_clear_stage(stage)
		_add_piece(stage, "yard_bollard", Vector3.ZERO)
		stage.add_child(_make_ball()).position = Vector3(2.4, 1.0, 0.0)
		await _shot(cam, Vector3(3.4, 2.2, -4.6), Vector3(0.3, 1.4, 0.0), "a_bollard_5m.png")
		await _shot(cam, Vector3(14.0, 5.5, -26.0), Vector3(0.0, 1.4, 0.0), "a_bollard_30m.png")
		await _shot(cam, Vector3(45.0, 16.0, -142.0), Vector3(0.0, 1.4, 0.0), "a_bollard_150m.png")

		# 2. Three ropes (straight + broken end + heap) together beside 2m ball
		_clear_stage(stage)
		_add_piece(stage, "yard_rope", Vector3(-2.6, 1.2, 2.0))
		_add_piece(stage, "yard_rope_end", Vector3(0.0, 1.2, 2.0))
		_add_piece(stage, "yard_rope_heap", Vector3(3.6, 0.0, 0.0))
		stage.add_child(_make_ball()).position = Vector3(-4.2, 1.0, 0.5)
		await _shot(cam, Vector3(0.5, 2.6, -5.2), Vector3(0.5, 0.7, 0.2), "a_ropes_5m.png")
		await _shot(cam, Vector3(8.0, 6.0, -28.0), Vector3(0.5, 0.7, 0.2), "a_ropes_30m.png")

		# 3. Mooring eye
		_clear_stage(stage)
		_add_piece(stage, "yard_mooring_eye", Vector3(0.0, 1.6, 0.5))
		stage.add_child(_make_ball()).position = Vector3(2.4, 1.0, 0.0)
		await _shot(cam, Vector3(2.2, 2.0, -4.4), Vector3(0.2, 1.4, 0.0), "a_eye_5m.png")

		# 4. Bank rib (+ curved wooden wall preview shell for contact check!)
		_clear_stage(stage)
		_add_piece(stage, "yard_bank_rib", Vector3(0.0, 0.85, 0.0))
		_add_piece(stage, "yard_bank_rib_detail1", Vector3(0.0, 0.85, 0.0))
		stage.add_child(_make_ball()).position = Vector3(2.2, 1.0, 0.0)
		await _shot(cam, Vector3(4.5, 3.6, 7.5), Vector3(-2.6, 2.5, 0.0), "a_rib_5m.png")
		await _shot(cam, Vector3(14.0, 7.0, 26.0), Vector3(-2.6, 2.5, 0.0), "a_rib_30m.png")

		# 5. Priority batch mini-scene showing all 6 together cleanly!
		_clear_stage(stage)
		_add_piece(stage, "yard_bollard", Vector3(0.0, 0.0, 0.0))
		for k in 5:
			_add_piece(stage, "yard_rope", Vector3(0.0, 2.2, -0.58 - k * 4.0))
		_add_piece(stage, "yard_rope_end", Vector3(2.4, 1.0, -10.0))
		_add_piece(stage, "yard_rope_heap", Vector3(-4.0, 0.0, -4.0))
		_add_piece(stage, "yard_mooring_eye", Vector3(0.0, 2.2, -20.6), PI)
		for rz in [-2.0, -7.0, -12.0]:
			_add_piece(stage, "yard_bank_rib", Vector3(-10.0, 0.85, rz), PI)
		stage.add_child(_make_ball()).position = Vector3(3.0, 1.0, -2.5)
		await _shot(cam, Vector3(13.0, 6.2, 7.5), Vector3(-2.0, 2.2, -8.5), "a_batch_scene.png")

	if _batch == "b" or _batch == "all":
		# 6. Lit barge (5m, 30m, 60m, 150m)
		_clear_stage(stage)
		_add_piece(stage, "yard_barge_lit", Vector3(0.0, 3.6, 0.0))
		_add_piece(stage, "yard_barge_lit_detail1", Vector3(0.0, 3.6, 0.0))
		stage.add_child(_make_ball()).position = Vector3(10.5, 1.0, -6.0)
		await _shot(cam, Vector3(6.5, 6.8, -14.5), Vector3(0.0, 5.2, 0.0), "b_barge_lit_5m.png")
		await _shot(cam, Vector3(16.0, 12.0, -28.0), Vector3(0.0, 5.0, 0.0), "b_barge_lit_30m.png")
		await _shot(cam, Vector3(28.0, 18.0, -54.0), Vector3(0.0, 4.8, 0.0), "b_barge_lit_60m.png")
		await _shot(cam, Vector3(65.0, 32.0, -135.0), Vector3(0.0, 4.8, 0.0), "b_barge_lit_150m.png")

		# 7. Split barge (front -Z view into open Room + radio glow!)
		_clear_stage(stage)
		_add_piece(stage, "yard_barge_split", Vector3(0.0, 0.0, 0.0))
		stage.add_child(_make_ball()).position = Vector3(0.0, 1.0, -5.0)
		await _shot(cam, Vector3(0.6, 3.4, -10.5), Vector3(0.0, 1.9, 3.5), "b_barge_split_in.png")
		await _shot(cam, Vector3(16.0, 11.0, -26.0), Vector3(0.0, 2.2, 0.0), "b_barge_split_30m.png")

		# 8. Stores: crate + broken beside it, drum + broken beside it
		_clear_stage(stage)
		_add_piece(stage, "yard_crate", Vector3(-3.0, 0.0, 0.0))
		_add_piece(stage, "yard_crate_broken", Vector3(-3.0, 0.0, -4.0))
		_add_piece(stage, "yard_drum", Vector3(3.0, 0.0, 0.0))
		_add_piece(stage, "yard_drum_broken", Vector3(3.0, 0.0, -4.0))
		stage.add_child(_make_ball()).position = Vector3(0.0, 1.0, -1.8)
		await _shot(cam, Vector3(0.0, 3.6, -9.8), Vector3(0.0, 1.0, -1.5), "b_stores_5m.png")
		await _shot(cam, Vector3(10.0, 8.0, -28.0), Vector3(0.0, 1.0, -1.5), "b_stores_30m.png")

		# 9. Wasteway log (whole + split apart beside it)
		_clear_stage(stage)
		_add_piece(stage, "wasteway_log", Vector3(0.0, 0.0, 0.0))
		var wl := _add_piece(stage, "wasteway_log", Vector3(0.0, 0.0, -3.5))
		if wl != null:
			var hl := wl.find_child("Half_L", true, false) as Node3D
			var hr := wl.find_child("Half_R", true, false) as Node3D
			if hl != null: hl.position.x -= 1.2
			if hr != null: hr.position.x += 1.2
		stage.add_child(_make_ball()).position = Vector3(0.0, 1.0, -6.2)
		await _shot(cam, Vector3(4.5, 3.0, -9.5), Vector3(0.0, 0.6, -1.5), "b_log_5m.png")

		# 10. Full barge yard scene (2 bollards, 40 m tight rope, lit barge on it, bank with 3 ribs, crates, drums)
		_clear_stage(stage)
		_add_piece(stage, "yard_bollard", Vector3(0.0, 0.0, 0.0))
		_add_piece(stage, "yard_bollard", Vector3(-16.0, 0.0, -4.0))
		for k in 10:
			_add_piece(stage, "yard_rope", Vector3(0.0, 2.2, -0.58 - k * 4.0))
		_add_piece(stage, "yard_mooring_eye", Vector3(0.0, 2.2, -40.8), PI)
		_add_piece(stage, "yard_barge_lit", Vector3(0.0, 3.6, -48.5))
		_add_piece(stage, "yard_barge_lit_detail1", Vector3(0.0, 3.6, -48.5))
		for rz in [-14.0, -19.0, -24.0]:
			_add_piece(stage, "yard_bank_rib", Vector3(14.0, 0.85, rz))
		_add_piece(stage, "yard_crate", Vector3(-4.5, 0.0, -6.0))
		_add_piece(stage, "yard_drum", Vector3(-4.2, 0.0, -9.2))
		_add_piece(stage, "yard_rope_heap", Vector3(3.8, 0.0, -5.0))
		_add_piece(stage, "wasteway_log", Vector3(-8.5, 0.0, -18.0), 0.35)
		stage.add_child(_make_ball()).position = Vector3(5.2, 1.0, -12.0)
		await _shot(cam, Vector3(22.0, 14.0, 12.0), Vector3(-2.0, 3.2, -26.0), "b_yard_scene_30m.png")
		await _shot(cam, Vector3(48.0, 28.0, 46.0), Vector3(-2.0, 3.0, -26.0), "b_yard_scene_150m.png")

	print("CAPTURE_DONE")
	quit(0)
