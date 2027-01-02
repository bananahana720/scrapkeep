extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Palette := preload("res://src/core/palette.gd")
const PbrPomLibrary := preload("res://src/presentation/pbr_pom_library.gd")
const WorldGrade := preload("res://src/presentation/world_grade.gd")

const DEFAULT_SIZE := Vector2i(1600, 900)
const SUN_ROTATION_DEG := Vector3(-28.0, -48.0, 0.0)
const PARK_SEED := 280928

const DEFAULT_PARK_SHOTS: Dictionary = {
	"01_dam_gameplay_chase": {"stage": 1, "eye": Vector3(128.0, 162.058, -458.4), "target": Vector3(128.0, 159.008, -432.0), "fov": 60.0, "show_hud": true, "keep_player": true},
	"02_dam_concrete_wall_oblique": {"stage": 1, "eye": Vector3(122.8, 159.107, -454.2), "target": Vector3(136.5, 160.007, -439.0), "fov": 44.0, "show_hud": false, "keep_player": true},
	"03_dam_canyon_floor_oblique": {"stage": 1, "eye": Vector3(23.6, 122.799, -297.0), "target": Vector3(31.5, 122.099, -285.5), "fov": 44.0, "show_hud": false, "keep_player": true},
	"04_flume_steel_ramp_oblique": {"stage": 2, "eye": Vector3(-345.41, 52.931, -243.374), "target": Vector3(-351.41, 50.631, -249.774), "fov": 44.0, "show_hud": false, "keep_player": false},
	"05_pit_bench_rock_oblique": {"stage": 3, "eye": Vector3(1.3, 48.388, -596.4), "target": Vector3(18.3, 48.938, -582.9), "fov": 46.0, "show_hud": false, "keep_player": false},
}

var _out_dir: String = ""
var _mode: String = "showcase"
var _specs_path: String = ""
var _only_shots: Array[String] = []
var _view_size: Vector2i = DEFAULT_SIZE
var _capture_park_ab: bool = false


func _initialize() -> void:
	for raw_arg: String in OS.get_cmdline_user_args():
		if raw_arg.begins_with("--out="):
			_out_dir = raw_arg.trim_prefix("--out=")
		elif raw_arg.begins_with("--mode="):
			_mode = raw_arg.trim_prefix("--mode=").strip_edges().to_lower()
		elif raw_arg.begins_with("--specs="):
			_specs_path = raw_arg.trim_prefix("--specs=")
		elif raw_arg.begins_with("--shots="):
			var raw_list: PackedStringArray = raw_arg.trim_prefix("--shots=").split(",", false)
			for item: String in raw_list:
				_only_shots.append(item.strip_edges())
		elif raw_arg.begins_with("--size="):
			var dims: PackedStringArray = raw_arg.trim_prefix("--size=").split("x", false)
			if dims.size() == 2:
				_view_size = Vector2i(maxi(320, int(dims[0])), maxi(180, int(dims[1])))
		elif raw_arg == "--ab":
			_capture_park_ab = true

	if _out_dir.is_empty():
		printerr("pbr_pom_compare: missing output directory argument")
		quit(2)
		return
	if DisplayServer.get_name() == "headless":
		printerr("pbr_pom_compare: requires a rendered display (xvfb + Vulkan/Lavapipe or GPU)")
		quit(2)
		return

	var mk_err: Error = DirAccess.make_dir_recursive_absolute(_out_dir)
	if mk_err != OK:
		printerr("pbr_pom_compare: failed to create output directory %s (err=%d)" % [_out_dir, mk_err])
		quit(2)
		return

	root.size = _view_size
	root.content_scale_size = _view_size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	_run.call_deferred()


func _run() -> void:
	var report: Dictionary = {
		"tool": "pbr_pom_compare.gd",
		"adapter": RenderingServer.get_video_adapter_name(),
		"mode": _mode,
		"size": [_view_size.x, _view_size.y],
		"archetypes": PbrPomLibrary.ids(),
		"showcase": {},
		"park": {},
	}

	if _mode == "showcase" or _mode == "both":
		report["showcase"] = await _run_showcase()
	if _mode == "park" or _mode == "both":
		report["park"] = await _run_park_shots()

	PbrPomLibrary.reset_for_tests()
	var json_file: FileAccess = FileAccess.open(_out_dir.path_join("compare_metrics.json"), FileAccess.WRITE)
	if json_file != null:
		var ok: bool = json_file.store_string(JSON.stringify(report, "\t"))
		json_file.close()
		if not ok:
			printerr("pbr_pom_compare: failed to write compare_metrics.json")
			quit(1)
			return
	print("pbr_pom_compare: completed mode=%s out=%s" % [_mode, _out_dir])
	quit(0)


func _run_showcase() -> Dictionary:
	var stage := Node3D.new()
	stage.name = "PomShowcaseStage"
	root.add_child(stage)

	var env_node := WorldEnvironment.new()
	env_node.environment = _build_showcase_environment()
	stage.add_child(env_node)

	var key_sun := DirectionalLight3D.new()
	key_sun.name = "KeySun"
	key_sun.light_color = Color(0.99, 0.91, 0.80)
	key_sun.light_energy = 2.35
	key_sun.light_specular = 0.65
	key_sun.shadow_enabled = true
	key_sun.shadow_blur = 1.2
	key_sun.directional_shadow_max_distance = 60.0
	key_sun.rotation_degrees = SUN_ROTATION_DEG
	stage.add_child(key_sun)

	var cool_fill := DirectionalLight3D.new()
	cool_fill.name = "SkyFill"
	cool_fill.light_color = Color(0.64, 0.78, 0.92)
	cool_fill.light_energy = 0.50
	cool_fill.light_specular = 0.0
	cool_fill.shadow_enabled = false
	cool_fill.rotation_degrees = Vector3(-42.0, SUN_ROTATION_DEG.y + 180.0, 0.0)
	stage.add_child(cool_fill)

	var bounce := DirectionalLight3D.new()
	bounce.name = "GroundBounce"
	bounce.light_color = Color(0.86, 0.80, 0.72)
	bounce.light_energy = 0.24
	bounce.light_specular = 0.0
	bounce.shadow_enabled = false
	bounce.rotation_degrees = Vector3(48.0, SUN_ROTATION_DEG.y, 0.0)
	stage.add_child(bounce)

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(36.0, 24.0)
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "ShowcaseFloor"
	floor_mi.mesh = floor_mesh
	floor_mi.material_override = Palette.solid(Palette.SLATE.darkened(0.32), 0.0)
	stage.add_child(floor_mi)

	var frame_mat: Material = Palette.solid(Palette.CHARCOAL, 0.0)
	var slab_mesh: ArrayMesh = _build_slab_mesh(2.3, 2.3, 0.14, 1.0)
	var plinth_mesh: ArrayMesh = _build_chamfer_plinth_mesh(0.62, 0.42, 0.62)

	var archetype_ids: Array[String] = PbrPomLibrary.ids()
	var spacing: float = 2.85
	var start_x: float = -spacing * float(archetype_ids.size() - 1) * 0.5
	var centres: Dictionary = {}

	for idx: int in archetype_ids.size():
		var id: String = archetype_ids[idx]
		var mat: ShaderMaterial = PbrPomLibrary.material(id)
		var group := Node3D.new()
		group.name = "Card_" + id
		var cx: float = start_x + float(idx) * spacing
		group.position = Vector3(cx, 0.0, 0.0)
		stage.add_child(group)
		centres[id] = group.position

		var backing := MeshInstance3D.new()
		var back_box := BoxMesh.new()
		back_box.size = Vector3(2.44, 0.10, 2.44)
		backing.mesh = back_box
		backing.position = Vector3(0.0, 0.18, 0.0)
		backing.rotation_degrees = Vector3(22.0, 0.0, 0.0)
		backing.material_override = frame_mat
		group.add_child(backing)

		var slab := MeshInstance3D.new()
		slab.name = "Slab_" + id
		slab.mesh = slab_mesh
		slab.position = Vector3(0.0, 0.24, 0.02)
		slab.rotation_degrees = Vector3(22.0, 0.0, 0.0)
		if mat != null:
			slab.material_override = mat
		group.add_child(slab)

		var plinth := MeshInstance3D.new()
		plinth.name = "Plinth_" + id
		plinth.mesh = plinth_mesh
		plinth.position = Vector3(0.72, 0.24, 1.38)
		plinth.rotation_degrees = Vector3(0.0, -28.0, 0.0)
		if mat != null:
			plinth.material_override = mat
		group.add_child(plinth)

	var cam := Camera3D.new()
	cam.name = "ShowcaseCamera"
	cam.fov = 34.0
	cam.near = 0.08
	cam.far = 120.0
	stage.add_child(cam)
	cam.make_current()

	var toward_sun: Vector3 = key_sun.global_basis.z.normalized()
	PbrPomLibrary.bind_viewport(root)
	PbrPomLibrary.sync_sun(toward_sun)

	var metrics: Dictionary = {}

	# 1. Full 5-archetype oblique lineup: BEFORE (POM off) vs AFTER (POM high) + Medium tier.
	if _want_shot("showcase_grid"):
		cam.fov = 36.0
		cam.global_position = Vector3(0.0, 2.75, 11.4)
		cam.look_at(Vector3(0.0, 0.45, 0.2), Vector3.UP)
		PbrPomLibrary.sync_camera(cam.global_position)
		PbrPomLibrary.apply_tier("low")
		PbrPomLibrary.set_depth_scale(0.0)
		var grid_before: Image = await _capture_frame()
		var _sb: Error = grid_before.save_png(_out_dir.path_join("showcase_grid_before.png"))

		PbrPomLibrary.apply_tier("medium")
		var grid_med: Image = await _capture_frame()
		var _sm: Error = grid_med.save_png(_out_dir.path_join("showcase_grid_medium.png"))

		PbrPomLibrary.apply_tier("high")
		PbrPomLibrary.set_depth_scale(1.0)
		var grid_after: Image = await _capture_frame()
		var _sa: Error = grid_after.save_png(_out_dir.path_join("showcase_grid_after.png"))

		metrics["showcase_grid"] = _compare_images(grid_before, grid_after)
		metrics["showcase_grid_medium_vs_before"] = _compare_images(grid_before, grid_med)

	# 2. Close-up grazing oblique macro pairs for each of the 5 archetypes.
	for id: String in archetype_ids:
		var shot_key: String = "closeup_" + id
		if not _want_shot(shot_key):
			continue
		var center: Vector3 = centres[id]
		cam.fov = 32.0
		cam.global_position = center + Vector3(-0.78, 1.38, 2.32)
		cam.look_at(center + Vector3(0.06, 0.30, 0.16), Vector3.UP)
		PbrPomLibrary.sync_camera(cam.global_position)

		PbrPomLibrary.apply_tier("low")
		PbrPomLibrary.set_depth_scale(0.0)
		var img_before: Image = await _capture_frame()
		var _cb: Error = img_before.save_png(_out_dir.path_join(shot_key + "_before.png"))

		PbrPomLibrary.apply_tier("high")
		PbrPomLibrary.set_depth_scale(1.0)
		var img_after: Image = await _capture_frame()
		var _ca: Error = img_after.save_png(_out_dir.path_join(shot_key + "_after.png"))

		metrics[shot_key] = _compare_images(img_before, img_after)

	stage.queue_free()
	await process_frame
	return metrics


@warning_ignore_start("unsafe_method_access", "unsafe_property_access")
func _run_park_shots() -> Dictionary:
	var shots: Dictionary = _load_park_specs()
	if shots.is_empty():
		return {}

	seed(PARK_SEED)
	var _init_preset: bool = GraphicsPreset.apply("high")
	root.disable_3d = true
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)

	while game.flow == null:
		await process_frame
	await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(999999.0)
	game.player.source = Intent.Scripted.new()

	var current_stage: int = 1
	await _wait_stage_ready(game, current_stage)

	game.player.set_frozen(true)

	var cam := Camera3D.new()
	cam.name = "PomCompareParkCamera"
	cam.near = 0.25
	cam.far = 2000.0
	game.add_child(cam)
	cam.make_current()
	_bind_terrain_camera(cam)

	var results: Dictionary = {}
	for shot_id_raw: Variant in shots.keys():
		var shot_id: String = String(shot_id_raw)
		if not _want_shot(shot_id):
			continue
		var spec: Dictionary = shots[shot_id]
		var target_stage: int = int(spec.get("stage", 1))
		if target_stage != current_stage and game.ctx.terrain != null:
			root.disable_3d = true
			game.ctx.terrain.prepare(target_stage)
			game.ctx.terrain.use(target_stage)
			current_stage = target_stage
			await _wait_stage_ready(game, current_stage)
			_bind_terrain_camera(cam)

		var keep_player: bool = bool(spec.get("keep_player", false))
		if not keep_player:
			game.player.body().global_position = Vector3(-400.0, 400.0, -400.0)
		var show_hud: bool = bool(spec.get("show_hud", false))
		for layer_node: Node in game.find_children("*", "CanvasLayer", true, false):
			if layer_node is CanvasLayer:
				var layer: CanvasLayer = layer_node
				layer.visible = show_hud

		var eye: Vector3 = _parse_vec3(spec.get("eye", Vector3(0.0, 10.0, 540.0)))
		var target_raw: Variant = spec.get("target", spec.get("at", Vector3(0.0, 40.0, 640.0)))
		var at: Vector3 = _parse_vec3(target_raw)
		if bool(spec.get("eye_above_ground", false)) and game.ctx.terrain != null:
			var offset_y: float = float(spec.get("eye_height_offset", 2.0))
			eye.y = float(game.ctx.terrain.height(eye.x, eye.z)) + offset_y
		if bool(spec.get("at_above_ground", false)) and game.ctx.terrain != null:
			var at_offset_y: float = float(spec.get("at_height_offset", 1.0))
			at.y = float(game.ctx.terrain.height(at.x, at.z)) + at_offset_y

		cam.fov = float(spec.get("fov", 60.0))
		cam.global_position = eye
		cam.look_at(at, Vector3.UP)
		PbrPomLibrary.sync_camera(cam.global_position)

		var preset_name: String = String(spec.get("preset", "high"))
		var _applied: bool = GraphicsPreset.apply(preset_name)
		root.disable_3d = false
		var img_after: Image = await _capture_frame(4)
		var after_name: String = shot_id + ".png"
		var _sa: Error = img_after.save_png(_out_dir.path_join(after_name))

		var entry: Dictionary = {
			"stage": current_stage,
			"preset": preset_name,
			"eye": [eye.x, eye.y, eye.z],
			"target": [at.x, at.y, at.z],
			"fov": cam.fov,
			"after_file": after_name,
			"after_stats": _image_stats(img_after),
		}

		if _capture_park_ab:
			PbrPomLibrary.apply_tier("low")
			PbrPomLibrary.set_depth_scale(0.0)
			var img_off: Image = await _capture_frame(4)
			var off_name: String = shot_id + "_pom_off.png"
			var _so: Error = img_off.save_png(_out_dir.path_join(off_name))
			entry["pom_off_file"] = off_name
			entry["ab_diff"] = _compare_images(img_off, img_after)
			var _restored: bool = GraphicsPreset.apply(preset_name)

		results[shot_id] = entry

	root.disable_3d = false
	game.queue_free()
	await process_frame
	return results


func _wait_stage_ready(game: Node, stage: int) -> void:
	for i: int in 900:
		await process_frame
		var ready: bool = game.ctx != null and game.ctx.terrain != null and bool(game.ctx.terrain.is_ready(stage))
		if ready and i > 90:
			break
@warning_ignore_restore("unsafe_method_access", "unsafe_property_access")


func _bind_terrain_camera(cam: Camera3D) -> void:
	for node: Node in root.find_children("*", "Terrain3D", true, false):
		if node.has_method("set_camera"):
			var _res: Variant = node.call("set_camera", cam)


func _load_park_specs() -> Dictionary:
	if _specs_path.is_empty():
		return DEFAULT_PARK_SHOTS
	if not FileAccess.file_exists(_specs_path):
		printerr("pbr_pom_compare: specs file not found: %s" % _specs_path)
		return DEFAULT_PARK_SHOTS
	var text: String = FileAccess.get_file_as_string(_specs_path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		printerr("pbr_pom_compare: specs JSON root must be a Dictionary")
		return DEFAULT_PARK_SHOTS
	var root_dict: Dictionary = parsed
	if root_dict.has("shots"):
		var raw_shots: Variant = root_dict["shots"]
		if raw_shots is Dictionary:
			return raw_shots
		if raw_shots is Array:
			var mapped: Dictionary = {}
			var arr: Array = raw_shots
			for idx: int in arr.size():
				var item: Variant = arr[idx]
				if item is Dictionary:
					var row: Dictionary = item
					var shot_id: String = String(row.get("id", "shot_%02d" % (idx + 1)))
					mapped[shot_id] = row
			return mapped
	return root_dict


func _parse_vec3(raw: Variant) -> Vector3:
	if raw is Vector3:
		return raw
	if raw is Array:
		var arr: Array = raw
		if arr.size() >= 3:
			return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO


func _want_shot(shot_id: String) -> bool:
	return _only_shots.is_empty() or _only_shots.has(shot_id)


func _capture_frame(settle_frames: int = 12) -> Image:
	for _i: int in settle_frames:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _build_showcase_environment() -> Environment:
	var e := Environment.new()
	for key: Variant in WorldGrade.BASE.keys():
		var prop: String = String(key)
		e.set(prop, WorldGrade.BASE[key])
	e.background_mode = Environment.BG_SKY
	e.sky = Palette.hdri_sky()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 0.55
	e.ambient_light_energy = 0.42
	e.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	e.tonemap_exposure = 1.08
	e.adjustment_saturation = 1.15
	e.ssao_enabled = true
	e.ssao_radius = 0.55
	e.ssao_intensity = 1.25
	e.ssao_detail = 0.45
	e.glow_enabled = false
	e.fog_enabled = false
	return e


func _build_slab_mesh(width: float, depth: float, thickness: float, uv_repeat: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = width * 0.5
	var hd: float = depth * 0.5
	var ht: float = thickness * 0.5
	var u_max: float = uv_repeat
	var v_max: float = uv_repeat

	# Top face (primary POM showcase face)
	_add_uv_quad(st,
		Vector3(-hw, ht, -hd), Vector3(hw, ht, -hd), Vector3(hw, ht, hd), Vector3(-hw, ht, hd),
		Vector2(0.0, 0.0), Vector2(u_max, 0.0), Vector2(u_max, v_max), Vector2(0.0, v_max),
		Vector3.UP)
	# Front lip (+Z)
	_add_uv_quad(st,
		Vector3(-hw, -ht, hd), Vector3(-hw, ht, hd), Vector3(hw, ht, hd), Vector3(hw, -ht, hd),
		Vector2(0.0, 0.0), Vector2(0.0, 0.12), Vector2(u_max, 0.12), Vector2(u_max, 0.0),
		Vector3(0.0, 0.0, 1.0))
	# Back lip (-Z)
	_add_uv_quad(st,
		Vector3(hw, -ht, -hd), Vector3(hw, ht, -hd), Vector3(-hw, ht, -hd), Vector3(-hw, -ht, -hd),
		Vector2(0.0, 0.0), Vector2(0.0, 0.12), Vector2(u_max, 0.12), Vector2(u_max, 0.0),
		Vector3(0.0, 0.0, -1.0))
	# Right lip (+X)
	_add_uv_quad(st,
		Vector3(hw, -ht, hd), Vector3(hw, ht, hd), Vector3(hw, ht, -hd), Vector3(hw, -ht, -hd),
		Vector2(0.0, 0.0), Vector2(0.0, 0.12), Vector2(v_max, 0.12), Vector2(v_max, 0.0),
		Vector3(1.0, 0.0, 0.0))
	# Left lip (-X)
	_add_uv_quad(st,
		Vector3(-hw, -ht, -hd), Vector3(-hw, ht, -hd), Vector3(-hw, ht, hd), Vector3(-hw, -ht, hd),
		Vector2(0.0, 0.0), Vector2(0.0, 0.12), Vector2(v_max, 0.12), Vector2(v_max, 0.0),
		Vector3(-1.0, 0.0, 0.0))

	st.generate_tangents()
	return st.commit()


func _build_chamfer_plinth_mesh(width: float, height: float, depth: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = width * 0.5
	var hh: float = height * 0.5
	var hd: float = depth * 0.5
	var b: float = 0.06
	var ix: float = hw - b
	var iy: float = hh - b
	var iz: float = hd - b

	# Top face
	_add_uv_quad(st,
		Vector3(-ix, hh, -iz), Vector3(ix, hh, -iz), Vector3(ix, hh, iz), Vector3(-ix, hh, iz),
		Vector2(0.0, 0.0), Vector2(0.5, 0.0), Vector2(0.5, 0.5), Vector2(0.0, 0.5), Vector3.UP)
	# Four vertical side faces (v=0.07 top -> v=0.42 bottom for upright texture orientation)
	_add_uv_quad(st,
		Vector3(-ix, iy, hd), Vector3(ix, iy, hd), Vector3(ix, -hh, hd), Vector3(-ix, -hh, hd),
		Vector2(0.0, 0.07), Vector2(0.5, 0.07), Vector2(0.5, 0.42), Vector2(0.0, 0.42), Vector3(0.0, 0.0, 1.0))
	_add_uv_quad(st,
		Vector3(ix, iy, -hd), Vector3(-ix, iy, -hd), Vector3(-ix, -hh, -hd), Vector3(ix, -hh, -hd),
		Vector2(0.0, 0.07), Vector2(0.5, 0.07), Vector2(0.5, 0.42), Vector2(0.0, 0.42), Vector3(0.0, 0.0, -1.0))
	_add_uv_quad(st,
		Vector3(hw, iy, iz), Vector3(hw, iy, -iz), Vector3(hw, -hh, -iz), Vector3(hw, -hh, iz),
		Vector2(0.0, 0.07), Vector2(0.5, 0.07), Vector2(0.5, 0.42), Vector2(0.0, 0.42), Vector3(1.0, 0.0, 0.0))
	_add_uv_quad(st,
		Vector3(-hw, iy, -iz), Vector3(-hw, iy, iz), Vector3(-hw, -hh, iz), Vector3(-hw, -hh, -iz),
		Vector2(0.0, 0.07), Vector2(0.5, 0.07), Vector2(0.5, 0.42), Vector2(0.0, 0.42), Vector3(-1.0, 0.0, 0.0))

	# Four top-edge bevel strips
	_add_uv_quad(st,
		Vector3(-ix, hh, iz), Vector3(ix, hh, iz), Vector3(ix, iy, hd), Vector3(-ix, iy, hd),
		Vector2(0.0, 0.0), Vector2(0.5, 0.0), Vector2(0.5, 0.07), Vector2(0.0, 0.07), Vector3(0.0, 1.0, 1.0).normalized())
	_add_uv_quad(st,
		Vector3(ix, hh, iz), Vector3(ix, hh, -iz), Vector3(hw, iy, -iz), Vector3(hw, iy, iz),
		Vector2(0.0, 0.0), Vector2(0.5, 0.0), Vector2(0.5, 0.07), Vector2(0.0, 0.07), Vector3(1.0, 1.0, 0.0).normalized())
	_add_uv_quad(st,
		Vector3(-ix, hh, -iz), Vector3(-ix, hh, iz), Vector3(-hw, iy, iz), Vector3(-hw, iy, -iz),
		Vector2(0.0, 0.0), Vector2(0.5, 0.0), Vector2(0.5, 0.07), Vector2(0.0, 0.07), Vector3(-1.0, 1.0, 0.0).normalized())
	_add_uv_quad(st,
		Vector3(ix, hh, -iz), Vector3(-ix, hh, -iz), Vector3(-ix, iy, -hd), Vector3(ix, iy, -hd),
		Vector2(0.0, 0.0), Vector2(0.5, 0.0), Vector2(0.5, 0.07), Vector2(0.0, 0.07), Vector3(0.0, 1.0, -1.0).normalized())

	# Four vertical corner chamfer strips and four top corner bevel triangles
	var corners: Array[Vector2] = [
		Vector2(1.0, 1.0),
		Vector2(1.0, -1.0),
		Vector2(-1.0, -1.0),
		Vector2(-1.0, 1.0),
	]
	for c_sign: Vector2 in corners:
		var sx: float = c_sign.x
		var sz: float = c_sign.y
		var z_bot := Vector3(sx * ix, -hh, sz * hd)
		var z_top := Vector3(sx * ix, iy, sz * hd)
		var x_top := Vector3(sx * hw, iy, sz * iz)
		var x_bot := Vector3(sx * hw, -hh, sz * iz)
		var t_cor := Vector3(sx * ix, hh, sz * iz)
		_add_uv_quad(st, z_top, x_top, x_bot, z_bot,
			Vector2(0.5, 0.07), Vector2(0.58, 0.07), Vector2(0.58, 0.42), Vector2(0.5, 0.42),
			Vector3(sx, 0.0, sz).normalized())
		_add_uv_tri(st, t_cor, z_top, x_top,
			Vector2(0.54, 0.0), Vector2(0.5, 0.07), Vector2(0.58, 0.07),
			Vector3(sx, 1.0, sz).normalized())

	# Watertight octagonal bottom cap
	var bot_center := Vector3(0.0, -hh, 0.0)
	var bot_ring: Array[Vector3] = [
		Vector3(-ix, -hh, hd), Vector3(ix, -hh, hd),
		Vector3(hw, -hh, iz), Vector3(hw, -hh, -iz),
		Vector3(ix, -hh, -hd), Vector3(-ix, -hh, -hd),
		Vector3(-hw, -hh, -iz), Vector3(-hw, -hh, iz),
	]
	for i: int in bot_ring.size():
		var p0: Vector3 = bot_ring[i]
		var p1: Vector3 = bot_ring[(i + 1) % bot_ring.size()]
		_add_uv_tri(st, bot_center, p0, p1,
			Vector2(0.25, 0.25), Vector2(0.25 + p0.x, 0.25 + p0.z), Vector2(0.25 + p1.x, 0.25 + p1.z),
			Vector3.DOWN)

	st.generate_tangents()
	return st.commit()


func _add_uv_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2, n: Vector3) -> void:
	_add_uv_tri(st, a, b, c, uva, uvb, uvc, n)
	_add_uv_tri(st, a, c, d, uva, uvc, uvd, n)


func _add_uv_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		uva: Vector2, uvb: Vector2, uvc: Vector2, n: Vector3) -> void:
	var p1: Vector3 = b
	var p2: Vector3 = c
	var uv1: Vector2 = uvb
	var uv2: Vector2 = uvc
	if (p1 - a).cross(p2 - a).dot(n) > 0.0:
		p1 = c
		p2 = b
		uv1 = uvc
		uv2 = uvb
	var pts: Array[Vector3] = [a, p1, p2]
	var uvs: Array[Vector2] = [uva, uv1, uv2]
	for i: int in 3:
		st.set_normal(n)
		st.set_uv(uvs[i])
		st.set_color(Color.WHITE)
		st.add_vertex(pts[i])


func _image_stats(img: Image) -> Dictionary:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var sum_l: float = 0.0
	var sum_l2: float = 0.0
	var count: int = 0
	for y: int in range(0, h, 4):
		for x: int in range(0, w, 4):
			var lum: float = img.get_pixel(x, y).get_luminance()
			sum_l += lum
			sum_l2 += lum * lum
			count += 1
	var mean_l: float = sum_l / maxf(float(count), 1.0)
	var std_l: float = sqrt(maxf(sum_l2 / maxf(float(count), 1.0) - mean_l * mean_l, 0.0))
	return {
		"mean_luma": snappedf(mean_l, 0.0001),
		"std_luma": snappedf(std_l, 0.0001),
		"samples": count,
	}


func _compare_images(before: Image, after: Image) -> Dictionary:
	var w: int = mini(before.get_width(), after.get_width())
	var h: int = mini(before.get_height(), after.get_height())
	var sum_diff: float = 0.0
	var max_diff: float = 0.0
	var changed: int = 0
	var count: int = 0
	for y: int in range(0, h, 2):
		for x: int in range(0, w, 2):
			var cb: Color = before.get_pixel(x, y)
			var ca: Color = after.get_pixel(x, y)
			var d: float = (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0
			sum_diff += d
			max_diff = maxf(max_diff, d)
			if d > 0.008:
				changed += 1
			count += 1
	var denom: float = maxf(float(count), 1.0)
	return {
		"before": _image_stats(before),
		"after": _image_stats(after),
		"mean_abs_diff": snappedf(sum_diff / denom, 0.0001),
		"max_diff": snappedf(max_diff, 0.0001),
		"changed_pct": snappedf(100.0 * float(changed) / denom, 0.01),
		"samples": count,
	}
