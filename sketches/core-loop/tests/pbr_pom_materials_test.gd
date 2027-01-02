extends SceneTree

# guards: src/presentation/pbr_pom_library.gd ids material apply_tier set_depth_scale sync_sun sync_camera bind_viewport warm_materials reset_for_tests _reset
# guards: src/presentation/graphics_preset.gd apply bind enter_world clear_lighting reset_for_tests
# guards: src/presentation/bake_warm.gd _collect_wave_materials
# guards: src/presentation/spillway_scenery.gd w1_pbr_material _w1_pom_material
# PLANT --plant-vertex-disp -> [POM shaders keep zero vertex displacement]
# PLANT --plant-flat-height -> [PBR+POM presets bind mipmapped textures with real height relief]
# PLANT --plant-tier-ignore -> [GraphicsPreset scales POM quality and depth across high, medium, and low]

const T := preload("res://tests/support/t.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const LIB_PATH: String = "res://src/presentation/pbr_pom_library.gd"
const POM_INC_PATH: String = "res://assets/shaders/pbr_pom.gdshaderinc"
const POM_SURFACE_SHADER_PATH: String = "res://assets/shaders/pbr_pom_surface.gdshader"
const UPGRADED_SHADERS: Array[String] = [
	"res://assets/shaders/world_surface.gdshaderinc",
	"res://assets/shaders/world_concrete.gdshaderinc",
	"res://assets/shaders/works_concrete.gdshader",
	"res://assets/shaders/works_steel.gdshader",
	"res://assets/park/canal_lining.gdshader",
	"res://assets/park/spillway_deck.gdshader",
]
const COMPILED_SHADERS: Array[String] = [
	"res://assets/shaders/pbr_pom_surface.gdshader",
	"res://assets/shaders/works_concrete.gdshader",
	"res://assets/shaders/works_steel.gdshader",
	"res://assets/park/canal_lining.gdshader",
	"res://assets/park/spillway_deck.gdshader",
]
const EXPECTED_ARCHETYPES: Array[String] = [
	"salvage_riveted_plate",
	"board_poured_concrete",
	"canyon_sandstone_strata",
	"kiln_industrial_brick",
	"quarry_cobble_paving",
]
const REQUIRED_SURFACE_UNIFORMS: Array[String] = [
	"albedo_tex",
	"normal_tex",
	"ormh_tex",
	"pom_depth",
	"pom_min_steps",
	"pom_max_steps",
	"pom_binary_steps",
	"pom_fade_start",
	"pom_fade_end",
	"pom_self_shadow",
]
const GLOBAL_UNIFORM_TYPES: Dictionary = {
	"pom_quality": "int",
	"pom_depth_scale": "float",
	"pom_sun_dir": "vec3",
	"pom_cam_pos": "vec4",
}
const W1_POM_SLOT_KINDS: Array[String] = [
	"brick_infill",
	"sluice_iron",
	"penstock_iron",
]
const MIN_HEIGHT_STD: float = 0.14
const MIN_HEIGHT_SPAN: float = 0.50
const SAMPLE_GRID: int = 64

var _t: T = T.new("pbr_pom_materials_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var globals_present: bool = _check_shaders_and_globals()
	var lib: Script = _load_pom_library()
	_check_library_and_textures(lib)
	_check_park_wiring_and_prewarm(lib)
	_check_tiers_sync_and_reset(lib, globals_present)
	await _check_visual_only_physics(globals_present)
	GraphicsPreset.reset_for_tests()
	BakeWarm.reset_for_tests()
	ParkTerrain.reset_for_tests()
	SimClock.ticks = false
	await process_frame
	quit(_t.verdict())


func _load_pom_library() -> Script:
	var exists: bool = ResourceLoader.exists(LIB_PATH)
	var _c1: bool = _t.check("PbrPomLibrary script exists", exists, LIB_PATH)
	if not exists:
		return null
	var loaded: Resource = ResourceLoader.load(LIB_PATH)
	var script: Script = loaded as Script
	var _c2: bool = _t.check("PbrPomLibrary loads as Script", script != null, LIB_PATH)
	return script


func _check_shaders_and_globals() -> bool:
	var bad_globals: Array[String] = []
	for g_key: Variant in GLOBAL_UNIFORM_TYPES.keys():
		var g_name: String = String(g_key)
		var setting_key: String = "shader_globals/" + g_name
		if not ProjectSettings.has_setting(setting_key):
			bad_globals.append(g_name + ":missing")
			continue
		var entry_raw: Variant = ProjectSettings.get_setting(setting_key)
		if not (entry_raw is Dictionary):
			bad_globals.append(g_name + ":not-dict")
			continue
		var entry: Dictionary = entry_raw
		var want_type: String = String(GLOBAL_UNIFORM_TYPES[g_name])
		if String(entry.get("type", "")) != want_type:
			bad_globals.append("%s:type=%s" % [g_name, String(entry.get("type", ""))])
	var globals_present: bool = bad_globals.is_empty()
	var _c1: bool = _t.check(
		"project.godot declares POM shader globals",
		globals_present,
		"issues=%s" % [str(bad_globals)],
	)

	var inc_exists: bool = FileAccess.file_exists(POM_INC_PATH)
	var inc_text: String = FileAccess.get_file_as_string(POM_INC_PATH) if inc_exists else ""
	var inc_ok: bool = (
		inc_exists
		and inc_text.contains("global uniform int pom_quality;")
		and inc_text.contains("global uniform float pom_depth_scale;")
		and inc_text.contains("global uniform vec3 pom_sun_dir;")
		and inc_text.contains("global uniform vec4 pom_cam_pos;")
		and inc_text.contains("pom_march_2d(")
		and inc_text.contains("pom_march_array(")
		and inc_text.contains("pom_sun_shadow_array(")
	)
	var _c2: bool = _t.check("pbr_pom.gdshaderinc defines globals and POM marchers", inc_ok, POM_INC_PATH)

	var surface_exists: bool = ResourceLoader.exists(POM_SURFACE_SHADER_PATH)
	var surface_shader: Shader = (
		ResourceLoader.load(POM_SURFACE_SHADER_PATH) as Shader if surface_exists else null
	)
	var missing_uniforms: Array[String] = []
	if surface_shader != null:
		var exposed: Dictionary = _uniform_names(surface_shader)
		for u_name: String in REQUIRED_SURFACE_UNIFORMS:
			if not exposed.has(u_name):
				missing_uniforms.append(u_name)
	else:
		missing_uniforms = REQUIRED_SURFACE_UNIFORMS.duplicate()
	var _c3: bool = _t.check(
		"pbr_pom_surface.gdshader compiles and exposes POM uniforms",
		(surface_shader != null) and missing_uniforms.is_empty(),
		"missing=%s" % [str(missing_uniforms)],
	)

	var unlinked: Array[String] = []
	for path: String in UPGRADED_SHADERS:
		if not FileAccess.file_exists(path):
			unlinked.append(path + ":missing")
			continue
		var code: String = FileAccess.get_file_as_string(path)
		var direct: bool = code.contains("pbr_pom.gdshaderinc")
		var transitive: bool = (
			(
				path.ends_with("world_concrete.gdshaderinc")
				and code.contains("world_surface.gdshaderinc")
				and code.contains("pom_march_array(")
			)
			or (
				path.ends_with("canal_lining.gdshader")
				and code.contains("world_concrete.gdshaderinc")
				and code.contains("world_concrete_frame(")
			)
		)
		if not (direct or transitive):
			unlinked.append(path + ":no-pom-hook")
	var _c4: bool = _t.check(
		"world, concrete, and deck shaders integrate pbr_pom.gdshaderinc",
		unlinked.is_empty(),
		str(unlinked),
	)

	var compile_bad: Array[String] = []
	for path: String in COMPILED_SHADERS:
		if not ResourceLoader.exists(path):
			compile_bad.append(path + ":missing")
			continue
		var sh: Shader = ResourceLoader.load(path) as Shader
		if sh == null or sh.get_shader_uniform_list().is_empty():
			compile_bad.append(path + ":no-uniforms")
	var _c5: bool = _t.check(
		"POM spatial shaders load with compiled uniform lists",
		compile_bad.is_empty(),
		str(compile_bad),
	)

	var vertex_offenders: Array[String] = []
	var scan_paths: Array[String] = [POM_INC_PATH, POM_SURFACE_SHADER_PATH]
	scan_paths.append_array(UPGRADED_SHADERS)
	for path: String in scan_paths:
		if not FileAccess.file_exists(path):
			vertex_offenders.append(path + ":missing")
			continue
		var text: String = FileAccess.get_file_as_string(path)
		if path == POM_SURFACE_SHADER_PATH and T.plant_active("--plant-vertex-disp"):
			text += "\nVERTEX += NORMAL * 0.05;\n"
		if _assigns_vertex(text):
			vertex_offenders.append(path)
	var _c6: bool = _t.check(
		"POM shaders keep zero vertex displacement",
		vertex_offenders.is_empty(),
		str(vertex_offenders),
	)
	return globals_present


func _check_library_and_textures(lib: Script) -> void:
	if lib == null:
		var _f1: bool = _t.check("PbrPomLibrary registers all 5 archetypes", false, "library missing")
		var _f2: bool = _t.check("PBR+POM presets keep safe POM parameter bounds", false, "library missing")
		var _f3: bool = _t.check("PBR+POM presets bind mipmapped textures with real height relief", false, "library missing")
		return

	var ids_raw: Variant = lib.call("ids")
	var ids: Array[String] = []
	if ids_raw is Array:
		var ids_arr: Array = ids_raw
		for item: Variant in ids_arr:
			ids.append(String(item))
	var missing_ids: Array[String] = []
	for want: String in EXPECTED_ARCHETYPES:
		if not (want in ids):
			missing_ids.append(want)
	var _c1: bool = _t.check(
		"PbrPomLibrary registers all 5 archetypes",
		(ids.size() == EXPECTED_ARCHETYPES.size()) and missing_ids.is_empty(),
		"got=%s missing=%s" % [str(ids), str(missing_ids)],
	)

	var bound_issues: Array[String] = []
	var tex_issues: Array[String] = []
	var height_notes: Array[String] = []
	for id: String in EXPECTED_ARCHETYPES:
		var mat_raw: Variant = lib.call("material", id)
		var mat: ShaderMaterial = null
		if mat_raw is ShaderMaterial:
			mat = mat_raw
		if mat == null:
			bound_issues.append("%s:null-material" % id)
			tex_issues.append("%s:null-material" % id)
			continue
		var cached_raw: Variant = lib.call("material", id)
		if not is_same(cached_raw, mat):
			bound_issues.append("%s:not-cached" % id)
		if mat.shader == null or mat.shader.resource_path != POM_SURFACE_SHADER_PATH:
			bound_issues.append("%s:wrong-shader" % id)

		var depth: float = float(mat.get_shader_parameter("pom_depth"))
		var min_s: int = int(mat.get_shader_parameter("pom_min_steps"))
		var max_s: int = int(mat.get_shader_parameter("pom_max_steps"))
		var bin_s: int = int(mat.get_shader_parameter("pom_binary_steps"))
		var f_start: float = float(mat.get_shader_parameter("pom_fade_start"))
		var f_end: float = float(mat.get_shader_parameter("pom_fade_end"))
		var self_sh: float = float(mat.get_shader_parameter("pom_self_shadow"))
		if (
			(depth < 0.01)
			or (depth > 0.12)
			or (min_s < 4)
			or (max_s > 48)
			or (min_s > max_s)
			or (bin_s < 1)
			or (bin_s > 8)
			or (f_start <= 0.0)
			or (f_end <= f_start)
			or (self_sh < 0.0)
			or (self_sh > 1.0)
		):
			bound_issues.append(
				"%s:depth=%.3f steps=%d..%d bin=%d fade=%.1f..%.1f sh=%.2f"
				% [id, depth, min_s, max_s, bin_s, f_start, f_end, self_sh]
			)

		for map_key: String in ["albedo_tex", "normal_tex", "ormh_tex"]:
			var tex_raw: Variant = mat.get_shader_parameter(map_key)
			var tex: Texture2D = null
			if tex_raw is Texture2D:
				tex = tex_raw
			if tex == null:
				tex_issues.append("%s:%s=null" % [id, map_key])
				continue
			var w: int = tex.get_width()
			var h: int = tex.get_height()
			if w < 64 or h < 64 or w > 2048 or h > 2048:
				tex_issues.append("%s:%s=%dx%d" % [id, map_key, w, h])
			var gpu_img: Image = tex.get_image()
			if gpu_img == null or not gpu_img.has_mipmaps():
				tex_issues.append("%s:%s=no-mipmaps" % [id, map_key])
			if map_key == "ormh_tex":
				var stats: Vector2 = _sample_height_stats(tex.resource_path)
				var std_h: float = 0.0 if T.plant_active("--plant-flat-height") else stats.x
				var span_h: float = 0.0 if T.plant_active("--plant-flat-height") else stats.y
				height_notes.append("%s(std=%.3f,span=%.2f)" % [id, std_h, span_h])
				if std_h < MIN_HEIGHT_STD or span_h < MIN_HEIGHT_SPAN:
					tex_issues.append("%s:flat-height(std=%.3f,span=%.2f)" % [id, std_h, span_h])

	var _c2: bool = _t.check("PBR+POM presets keep safe POM parameter bounds", bound_issues.is_empty(), str(bound_issues))
	var _c3: bool = _t.check(
		"PBR+POM presets bind mipmapped textures with real height relief",
		tex_issues.is_empty(),
		"issues=%s stats=%s" % [str(tex_issues), ", ".join(height_notes)],
	)


func _check_park_wiring_and_prewarm(lib: Script) -> void:
	var slot_issues: Array[String] = []
	for kind: String in W1_POM_SLOT_KINDS:
		var mat: ShaderMaterial = SpillwayScenery.w1_pbr_material(kind)
		if mat == null or mat.shader == null or mat.shader.resource_path != POM_SURFACE_SHADER_PATH:
			slot_issues.append(kind + ":not-pom")
			continue
		if not bool(mat.get_shader_parameter("triplanar_mode")):
			slot_issues.append(kind + ":no-triplanar")
		if not bool(mat.get_shader_parameter("use_vertex_color")):
			slot_issues.append(kind + ":no-vcolor")
		var tint_raw: Variant = mat.get_shader_parameter("tint_color")
		var tint: Color = Color.BLACK
		if tint_raw is Color:
			tint = tint_raw
		if not tint.is_equal_approx(Color(1.0, 1.0, 1.0, 1.0)):
			slot_issues.append(kind + ":tint=" + tint.to_html(true))
	var _c1: bool = _t.check(
		"SpillwayScenery wires W1 brick and iron slots to PBR+POM",
		slot_issues.is_empty(),
		str(slot_issues),
	)

	var warm_count: int = 0
	var warm_mats: Array[Material] = []
	if lib != null:
		var warm_raw: Variant = lib.call("warm_materials")
		if warm_raw is Array:
			var warm_arr: Array = warm_raw
			for m: Variant in warm_arr:
				if m is Material:
					var mat_item: Material = m
					warm_mats.append(mat_item)
		warm_count = warm_mats.size()
	var _c2: bool = _t.eq("PbrPomLibrary.warm_materials returns all 5 presets", warm_count, EXPECTED_ARCHETYPES.size())

	var holder: Node3D = Node3D.new()
	root.add_child(holder)
	var warmed_total: int = BakeWarm.warm_wave_shaders(holder)
	var seen_mats: Dictionary = {}
	for child: Node in holder.get_children():
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child as MeshInstance3D
			if mi.material_override != null:
				seen_mats[mi.material_override] = true
	var missing_warm: int = 0
	for pom_mat: Material in warm_mats:
		if not seen_mats.has(pom_mat):
			missing_warm += 1
	holder.free()
	BakeWarm.reset_for_tests()
	var _c3: bool = _t.check(
		"BakeWarm.warm_wave_shaders prewarms all 5 PBR+POM materials",
		(warmed_total > 0) and (warm_count == EXPECTED_ARCHETYPES.size()) and (missing_warm == 0),
		"total=%d pom=%d missing=%d" % [warmed_total, warm_count, missing_warm],
	)

	var driver_text: String = FileAccess.get_file_as_string("res://tools/test_batch_driver.gd")
	var _c4: bool = _t.check(
		"test_batch_driver resets PbrPomLibrary for --shuffle runs",
		driver_text.contains("PbrPomLibrary._reset()") or driver_text.contains("PbrPomLibrary.reset_for_tests()"),
		"test_batch_driver.gd",
	)


func _check_tiers_sync_and_reset(lib: Script, globals_present: bool) -> void:
	if lib == null or not globals_present:
		var _f1: bool = _t.check("GraphicsPreset scales POM quality and depth across high, medium, and low", false, "POM library or globals missing")
		var _f2: bool = _t.check("PbrPomLibrary sync_sun, sync_camera, and bind_viewport update globals", false, "POM library or globals missing")
		var _f3: bool = _t.check("GraphicsPreset.reset_for_tests restores POM defaults cleanly", false, "POM library or globals missing")
		return

	GraphicsPreset.reset_for_tests()
	var consts: Dictionary = lib.get_script_constant_map()
	var lib_q_raw: Variant = consts.get("TIER_QUALITY", {})
	var lib_d_raw: Variant = consts.get("TIER_DEPTH_SCALE", {})
	var lib_q: Dictionary = {}
	if lib_q_raw is Dictionary:
		lib_q = lib_q_raw
	var lib_d: Dictionary = {}
	if lib_d_raw is Dictionary:
		lib_d = lib_d_raw

	var expected_tiers: Array[Dictionary] = [
		{"name": "high", "q": 2, "d": 1.0},
		{"name": "medium", "q": 1, "d": 0.85},
		{"name": "low", "q": 0, "d": 0.0},
	]
	var tier_issues: Array[String] = []
	for spec: Dictionary in expected_tiers:
		var tier_name: String = String(spec["name"])
		var want_q: int = int(spec["q"])
		var want_d: float = float(spec["d"])
		if not GraphicsPreset.PRESETS.has(tier_name):
			tier_issues.append(tier_name + ":missing-preset")
			continue
		var preset_raw: Variant = GraphicsPreset.PRESETS[tier_name]
		var preset_row: Dictionary = {}
		if preset_raw is Dictionary:
			preset_row = preset_raw
		var row_q: int = 2 if (T.plant_active("--plant-tier-ignore") and tier_name != "high") else int(preset_row.get("pom_quality", -1))
		var row_d: float = 1.0 if (T.plant_active("--plant-tier-ignore") and tier_name != "high") else float(preset_row.get("pom_depth_scale", -1.0))
		if row_q != want_q or not is_equal_approx(row_d, want_d):
			tier_issues.append("%s:preset=(%d,%.2f)" % [tier_name, row_q, row_d])
		if int(lib_q.get(tier_name, -1)) != want_q or not is_equal_approx(float(lib_d.get(tier_name, -1.0)), want_d):
			tier_issues.append("%s:lib=(%s,%s)" % [tier_name, str(lib_q.get(tier_name, -1)), str(lib_d.get(tier_name, -1.0))])
		if not GraphicsPreset.apply(tier_name):
			tier_issues.append(tier_name + ":apply-false")
			continue
		# Native renderer stores globals; headless dummy renderer returns null (check when non-null).
		var pub_q: Variant = RenderingServer.global_shader_parameter_get(&"pom_quality")
		var pub_d: Variant = RenderingServer.global_shader_parameter_get(&"pom_depth_scale")
		if pub_q != null and int(pub_q) != want_q:
			tier_issues.append("%s:rs_q=%s" % [tier_name, str(pub_q)])
		if pub_d != null and not is_equal_approx(float(pub_d), want_d):
			tier_issues.append("%s:rs_d=%s" % [tier_name, str(pub_d)])

	var _c1: bool = _t.check(
		"GraphicsPreset scales POM quality and depth across high, medium, and low",
		tier_issues.is_empty(),
		str(tier_issues),
	)

	var sync_issues: Array[String] = []
	var _s1: Variant = lib.call("set_depth_scale", 0.5)
	_expect_global_float(&"pom_depth_scale", 0.5, "depth_0.5", sync_issues)
	var _s2: Variant = lib.call("set_depth_scale", -2.0)
	_expect_global_float(&"pom_depth_scale", 0.0, "depth_clamp_lo", sync_issues)
	var _s3: Variant = lib.call("set_depth_scale", 5.0)
	_expect_global_float(&"pom_depth_scale", 2.0, "depth_clamp_hi", sync_issues)
	var _s4: Variant = lib.call("set_depth_scale", NAN)
	_expect_global_float(&"pom_depth_scale", 0.0, "depth_nan", sync_issues)

	var custom_sun: Vector3 = Vector3(0.0, 2.0, -2.0)
	var _s5: Variant = lib.call("sync_sun", custom_sun)
	_expect_global_vec3(&"pom_sun_dir", custom_sun.normalized(), "sync_sun", sync_issues)

	var stage_node: Node3D = Node3D.new()
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	var cam: Camera3D = Camera3D.new()
	var env: Environment = Environment.new()
	stage_node.add_child(sun)
	stage_node.add_child(cam)
	root.add_child(stage_node)
	cam.global_position = Vector3(7.0, 9.0, -11.0)
	cam.current = true
	GraphicsPreset.bind(env, sun, root)
	var look_row: Dictionary = WorldLook.ROWS[2]
	GraphicsPreset.enter_world(stage_node, env, look_row, "world")
	var want_main_sun: Vector3 = (-WorldLook.sun_way(look_row)).normalized()
	_expect_global_vec3(&"pom_sun_dir", want_main_sun, "enter_world_sun", sync_issues)
	_expect_global_vec4(&"pom_cam_pos", Vector4(7.0, 9.0, -11.0, 1.0), "bind_viewport_cam", sync_issues)

	# Regression guard: a TitleViewport-style SubViewport must never clobber main pom_cam_pos or pom_sun_dir.
	var sub_vp: SubViewport = SubViewport.new()
	sub_vp.own_world_3d = true
	sub_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var sub_sun: DirectionalLight3D = DirectionalLight3D.new()
	var sub_cam: Camera3D = Camera3D.new()
	var sub_env: Environment = Environment.new()
	sub_vp.add_child(sub_sun)
	sub_vp.add_child(sub_cam)
	stage_node.add_child(sub_vp)
	sub_cam.global_position = Vector3(900.0, 10.0, 900.0)
	sub_cam.current = true
	GraphicsPreset.bind(sub_env, sub_sun, sub_vp)
	GraphicsPreset.enter_world(sub_vp, sub_env, WorldLook.ROWS[3], "world")
	var _reapply_hi: bool = GraphicsPreset.apply("high")
	_expect_global_vec3(&"pom_sun_dir", want_main_sun, "subviewport_no_sun_clobber", sync_issues)
	_expect_global_vec4(&"pom_cam_pos", Vector4(7.0, 9.0, -11.0, 1.0), "subviewport_no_cam_clobber", sync_issues)

	var _s6: Variant = lib.call("sync_camera", Vector3(12.0, 34.0, -56.0))
	_expect_global_vec4(&"pom_cam_pos", Vector4(12.0, 34.0, -56.0, 1.0), "sync_camera", sync_issues)
	GraphicsPreset.clear_lighting(env, "world")
	_expect_global_vec3(&"pom_sun_dir", (-WorldLook.sun_way(WorldLook.ROWS[1])).normalized(), "clear_lighting_sun", sync_issues)
	stage_node.free()

	var _c2: bool = _t.check(
		"PbrPomLibrary sync_sun, sync_camera, and bind_viewport update globals",
		sync_issues.is_empty(),
		str(sync_issues),
	)

	var _ok_low: bool = GraphicsPreset.apply("low")
	GraphicsPreset.reset_for_tests()
	var reset_issues: Array[String] = []
	if GraphicsPreset.current != "high":
		reset_issues.append("current=" + GraphicsPreset.current)
	var pub_q_r: Variant = RenderingServer.global_shader_parameter_get(&"pom_quality")
	if pub_q_r != null and int(pub_q_r) != 2:
		reset_issues.append("rs_q=" + str(pub_q_r))
	_expect_global_float(&"pom_depth_scale", 1.0, "reset_depth", reset_issues)
	_expect_global_vec4(&"pom_cam_pos", Vector4.ZERO, "reset_cam", reset_issues)
	var after_raw: Variant = lib.call("material", EXPECTED_ARCHETYPES[0])
	var after_mat: ShaderMaterial = null
	if after_raw is ShaderMaterial:
		after_mat = after_raw
	if after_mat == null or after_mat.shader == null or after_mat.shader.resource_path != POM_SURFACE_SHADER_PATH:
		reset_issues.append("material_reload_failed")
	var _c3: bool = _t.check(
		"GraphicsPreset.reset_for_tests restores POM defaults cleanly",
		reset_issues.is_empty(),
		str(reset_issues),
	)


func _expect_global_float(param: StringName, want: float, label: String, issues: Array[String]) -> void:
	var val: Variant = RenderingServer.global_shader_parameter_get(param)
	if val != null and not is_equal_approx(float(val), want):
		issues.append("%s:got=%s,want=%.3f" % [label, str(val), want])


func _expect_global_vec3(param: StringName, want: Vector3, label: String, issues: Array[String]) -> void:
	var val: Variant = RenderingServer.global_shader_parameter_get(param)
	if val == null:
		return
	if val is Vector3:
		var got: Vector3 = val
		if not got.is_equal_approx(want):
			issues.append("%s:got=%s,want=%s" % [label, str(got), str(want)])
	else:
		issues.append("%s:got=%s,want=%s" % [label, str(val), str(want)])


func _expect_global_vec4(param: StringName, want: Vector4, label: String, issues: Array[String]) -> void:
	var val: Variant = RenderingServer.global_shader_parameter_get(param)
	if val == null:
		return
	if val is Vector4:
		var got: Vector4 = val
		if not got.is_equal_approx(want):
			issues.append("%s:got=%s,want=%s" % [label, str(got), str(want)])
	else:
		issues.append("%s:got=%s,want=%s" % [label, str(val), str(want)])


func _check_visual_only_physics(globals_present: bool) -> void:
	ParkTerrain.reset_for_tests()
	GraphicsPreset.reset_for_tests()
	SimClock.ticks = true

	var w: Node3D = Node3D.new()
	root.add_child(w)
	var cam: Camera3D = Camera3D.new()
	w.add_child(cam)
	cam.current = true

	var terrain: Terrain = Terrain.new(ParkDefs)
	await terrain.build(w)
	await process_frame
	terrain.use(1)
	await physics_frame

	var spawn: Vector3 = terrain.spawn_point(1)
	var probe_offsets: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(8.0, 0.0),
		Vector2(-8.0, 0.0),
		Vector2(0.0, 12.0),
		Vector2(14.0, 18.0),
		Vector2(-12.0, 16.0),
	]
	var space: PhysicsDirectSpaceState3D = w.get_world_3d().direct_space_state

	var _ok_hi: bool = GraphicsPreset.apply("high")
	await physics_frame
	var high_samples: Array[Dictionary] = _sample_ground_probes(terrain, space, spawn, probe_offsets)

	var _ok_lo: bool = GraphicsPreset.apply("low")
	await physics_frame
	var low_samples: Array[Dictionary] = _sample_ground_probes(terrain, space, spawn, probe_offsets)

	var physics_match: bool = high_samples.size() == probe_offsets.size() and low_samples.size() == probe_offsets.size()
	var worst_delta: float = 0.0
	for i: int in mini(high_samples.size(), low_samples.size()):
		var hi: Dictionary = high_samples[i]
		var lo: Dictionary = low_samples[i]
		var dh: float = absf(float(hi["height"]) - float(lo["height"]))
		worst_delta = maxf(worst_delta, dh)
		if dh > 0.0001:
			physics_match = false
		if bool(hi["hit"]) != bool(lo["hit"]):
			physics_match = false
		elif bool(hi["hit"]):
			var hp_raw: Variant = hi["pos"]
			var lp_raw: Variant = lo["pos"]
			var hn_raw: Variant = hi["normal"]
			var ln_raw: Variant = lo["normal"]
			var hp: Vector3 = hp_raw if hp_raw is Vector3 else Vector3.ZERO
			var lp: Vector3 = lp_raw if lp_raw is Vector3 else Vector3.ZERO
			var hn: Vector3 = hn_raw if hn_raw is Vector3 else Vector3.UP
			var ln: Vector3 = ln_raw if ln_raw is Vector3 else Vector3.UP
			var dp: float = hp.distance_to(lp)
			worst_delta = maxf(worst_delta, dp)
			if dp > 0.0001 or not hn.is_equal_approx(ln):
				physics_match = false

	var roll_ok: bool = true
	var rates: Array[int] = [60, 90, 120]
	var vel: Vector3 = Vector3(16.0, 0.0, 0.0)
	var push: Vector3 = Vector3(-6.0, 4.0, 5.0)
	for hz: int in rates:
		var dt: float = 1.0 / float(hz)
		var _a1: bool = GraphicsPreset.apply("high")
		var s_hi: Vector3 = DamageRule.shove(vel, push) * dt
		var b_hi: Vector3 = DamageRule.never_brake(push, vel) * dt
		var _a2: bool = GraphicsPreset.apply("low")
		var s_lo: Vector3 = DamageRule.shove(vel, push) * dt
		var b_lo: Vector3 = DamageRule.never_brake(push, vel) * dt
		if not s_hi.is_equal_approx(s_lo) or not b_hi.is_equal_approx(b_lo):
			roll_ok = false

	w.free()
	var _c1: bool = _t.check(
		"POM is visual-only with zero ground collider or momentum drift across tiers",
		globals_present and physics_match and roll_ok,
		"probes=%d worst_delta=%.6f roll_ok=%s" % [high_samples.size(), worst_delta, str(roll_ok)],
	)


func _sample_ground_probes(
	terrain: Terrain,
	space: PhysicsDirectSpaceState3D,
	origin: Vector3,
	offsets: Array[Vector2],
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for off: Vector2 in offsets:
		var x: float = origin.x + off.x
		var z: float = origin.z + off.y
		var y: float = terrain.height(x, z)
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			Vector3(x, y + 4.0, z),
			Vector3(x, y - 4.0, z),
			1,
		)
		var hit: Dictionary = space.intersect_ray(ray)
		out.append({
			"height": y,
			"hit": not hit.is_empty(),
			"pos": hit.get("position", Vector3.ZERO),
			"normal": hit.get("normal", Vector3.UP),
		})
	return out


func _sample_height_stats(res_path: String) -> Vector2:
	if res_path.is_empty():
		return Vector2.ZERO
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	var img: Image = Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		return Vector2.ZERO
	var w: int = img.get_width()
	var h: int = img.get_height()
	var step_x: int = maxi(1, int(floor(float(w) / float(SAMPLE_GRID))))
	var step_y: int = maxi(1, int(floor(float(h) / float(SAMPLE_GRID))))
	var count: int = 0
	var sum_v: float = 0.0
	var sum_sq: float = 0.0
	var min_v: float = 1.0
	var max_v: float = 0.0
	var y: int = 0
	while y < h:
		var x: int = 0
		while x < w:
			var v: float = img.get_pixel(x, y).a
			sum_v += v
			sum_sq += v * v
			min_v = minf(min_v, v)
			max_v = maxf(max_v, v)
			count += 1
			x += step_x
		y += step_y
	if count <= 0:
		return Vector2.ZERO
	var mean: float = sum_v / float(count)
	var variance: float = maxf(0.0, (sum_sq / float(count)) - mean * mean)
	return Vector2(sqrt(variance), max_v - min_v)


func _uniform_names(shader: Shader) -> Dictionary:
	var out: Dictionary = {}
	for entry: Variant in shader.get_shader_uniform_list():
		if entry is Dictionary:
			var row: Dictionary = entry
			out[String(row.get("name", ""))] = true
	return out


func _assigns_vertex(code: String) -> bool:
	var re: RegEx = RegEx.new()
	var err: Error = re.compile("(?m)\\bVERTEX\\s*([+\\-*/]?=)(?!=)")
	if err != OK:
		return true
	return re.search(code) != null
