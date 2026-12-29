extends SceneTree

# PLANT --plant-pom-low -> [low preset disables pom_quality global]
# PLANT --plant-l43-guard -> [upgraded shaders pass L43 zero-screen-slope-bump guard]

const Preset := preload("res://src/presentation/graphics_preset.gd")
const T := preload("res://tests/support/t.gd")

const POM_INC_PATH := "res://assets/shaders/craft_pom.gdshaderinc"
const WORLD_SURFACE_INC_PATH := "res://assets/shaders/world_surface.gdshaderinc"
const UPGRADED_SHADERS := [
	"res://assets/shaders/world_rock.gdshader",
	"res://assets/shaders/works_concrete.gdshader",
	"res://assets/shaders/foundry_bowl.gdshader",
	"res://assets/shaders/worn_surface.gdshader",
	"res://src/presentation/sandstone.gdshader",
	"res://assets/shaders/craft_master_weathering.gdshader",
]

var _t := T.new("pbr_pom_normals_test")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Preset.reset_for_tests()
	_check_pom_quality_preset()
	_check_pom_include_contract()
	_check_shader_compilation()
	_check_l43_and_pom_safety()
	Preset.reset_for_tests()
	quit(_t.verdict())


func _check_pom_quality_preset() -> void:
	_t.check("project.godot registers shader_globals/pom_quality",
		ProjectSettings.has_setting("shader_globals/pom_quality"), "shader_globals/pom_quality")
	if ProjectSettings.has_setting("shader_globals/pom_quality"):
		var row: Dictionary = ProjectSettings.get_setting("shader_globals/pom_quality")
		_t.check("project.godot pom_quality default is float 1.0",
			String(row.get("type", "")) == "float" and is_equal_approx(float(row.get("value", -1.0)), 1.0),
			str(row))
	_t.near("default pom_quality global starts at 1.0", _global_pom_quality(), 1.0, 0.0001)
	_t.check("apply high keeps pom_quality at 1.0",
		Preset.apply("high") and is_equal_approx(Preset.pom_quality(), 1.0) and is_equal_approx(_global_pom_quality(), 1.0),
		"pom_quality=%.2f" % _global_pom_quality())
	var low_ok := Preset.apply("low")
	var low_val := _global_pom_quality()
	if T.plant_active("--plant-pom-low"):
		low_val = 1.0
	_t.check("low preset disables pom_quality global",
		low_ok and is_equal_approx(Preset.pom_quality(), 0.0) and is_equal_approx(low_val, 0.0),
		"low pom_quality=%.2f" % low_val)
	_t.check("target preset enables pom_quality global at 1.0",
		Preset.apply("target") and is_equal_approx(Preset.pom_quality(), 1.0) and is_equal_approx(_global_pom_quality(), 1.0),
		"target pom_quality=%.2f" % _global_pom_quality())
	Preset.apply("low")
	Preset.reset_for_tests()
	_t.check("reset_for_tests restores pom_quality global to 1.0",
		Preset.current == "high" and is_equal_approx(Preset.pom_quality(), 1.0) and is_equal_approx(_global_pom_quality(), 1.0),
		"reset pom_quality=%.2f" % _global_pom_quality())


func _check_pom_include_contract() -> void:
	_t.check("craft_pom.gdshaderinc exists", FileAccess.file_exists(POM_INC_PATH), POM_INC_PATH)
	var code := FileAccess.get_file_as_string(POM_INC_PATH)
	for symbol in [
		"global uniform float pom_quality",
		"craft_pom_array",
		"craft_pom_occlusion",
		"craft_rnm_blend",
		"craft_rnm_mix",
		"craft_whiteout_slope_mix",
		"craft_specular_aa_roughness",
		"craft_wet_clearcoat",
	]:
		_t.check("craft_pom defines " + symbol, code.contains(symbol), symbol)
	_t.check("craft_pom fast-exits with zero taps on low quality or >36m",
		code.contains("pom_quality <= 0.01") and code.contains("cam_dist >= 36.0"),
		"fast-exit guard")
	_t.check("craft_pom uses zero cell+1.0 hashing (L42)", not _has_l42_cell_plus_one(code), POM_INC_PATH)
	_t.check("craft_pom never perturbs NORMAL (L43)", not _has_l43_normal_slope(code), POM_INC_PATH)


func _check_shader_compilation() -> void:
	var ws_code := FileAccess.get_file_as_string(WORLD_SURFACE_INC_PATH)
	_t.check("world_surface.gdshaderinc includes craft_pom.gdshaderinc",
		ws_code.contains("craft_pom.gdshaderinc") and ws_code.contains("craft_pom_array")
		and ws_code.contains("craft_whiteout_slope_mix") and ws_code.contains("craft_specular_aa_roughness"),
		WORLD_SURFACE_INC_PATH)
	for path: String in UPGRADED_SHADERS:
		var res := load(path) as Shader
		var ok := res != null and _shader_compiles_cleanly(res.code)
		_t.check("shader compiles cleanly: " + path.get_file(), ok, path)
		if res != null:
			_t.check("shader has zero vertex displacement: " + path.get_file(),
				not _assigns_vertex(res.code), path)


func _check_l43_and_pom_safety() -> void:
	var l43_clean := true
	var l42_clean := true
	var offenders: Array[String] = []
	var all_files: Array[String] = [POM_INC_PATH, WORLD_SURFACE_INC_PATH]
	for p: String in UPGRADED_SHADERS:
		all_files.append(p)
	for path: String in all_files:
		var code := FileAccess.get_file_as_string(path)
		if _has_l43_normal_slope(code) or code.contains("craft_bump_normal("):
			l43_clean = false
			offenders.append(path.get_file())
		if _has_l42_cell_plus_one(code):
			l42_clean = false
			offenders.append("L42:" + path.get_file())
	if T.plant_active("--plant-l43-guard"):
		var bad_sample := "void fragment() {\n\tfloat h = texture(albedo, UV).r;\n\tNORMAL = normalize(NORMAL - dFdx(VERTEX) * dFdx(h));\n}\n"
		if _has_l43_normal_slope(bad_sample):
			l43_clean = false
			offenders.append("planted_l43_fault")
	_t.check("upgraded shaders pass L43 zero-screen-slope-bump guard", l43_clean, ", ".join(offenders))
	_t.check("upgraded shaders pass L42 zero-cell+1.0-hash guard", l42_clean, ", ".join(offenders))

	# Verify our static guard catches synthetic L43 and broken-POM negative cases directly.
	var synthetic_l43 := "void fragment() {\n\tfloat r = env_noise3(p);\n\tNORMAL = normalize(NORMAL - dFdx(VERTEX) * dFdx(r));\n}\n"
	_t.check("negative case: L43 guard flags dFdx(noise) feeding NORMAL",
		_has_l43_normal_slope(synthetic_l43), "synthetic dFdx(noise)")
	var synthetic_tex_l43 := "void fragment() {\n\tvec3 c = texture(albedo, UV).rgb;\n\tfloat h = dot(c, vec3(0.3));\n\tNORMAL = normalize(NORMAL - dFdy(VERTEX) * dFdy(h));\n}\n"
	_t.check("negative case: L43 guard flags tainted texture relief feeding NORMAL",
		_has_l43_normal_slope(synthetic_tex_l43), "synthetic dFdy(texture)")
	var synthetic_safe_saa := "float saa(vec3 wn, float r) {\n\tvec3 dx = dFdx(wn);\n\tvec3 dy = dFdy(wn);\n\treturn sqrt(r * r + dot(dx, dx) + dot(dy, dy));\n}\n"
	_t.check("positive case: specular AA helper modifying roughness only is L43-safe",
		not _has_l43_normal_slope(synthetic_safe_saa), "roughness-only dFdx(normal)")

	# Verify every upgraded shader integrates craft_pom helpers (directly or via world_surface.gdshaderinc).
	for path: String in UPGRADED_SHADERS:
		var code := FileAccess.get_file_as_string(path)
		var uses_pom_inc := code.contains("craft_pom.gdshaderinc") or code.contains("world_surface.gdshaderinc")
		var uses_helper := code.contains("craft_specular_aa_roughness") or code.contains("craft_pom_array") \
			or code.contains("craft_rnm_") or code.contains("craft_wet_clearcoat")
		_t.check("shader integrates craft_pom helpers: " + path.get_file(), uses_pom_inc and uses_helper, path)


func _global_pom_quality() -> float:
	var val: Variant = RenderingServer.global_shader_parameter_get(Preset.POM_QUALITY_GLOBAL)
	if val == null:
		val = Preset.last_published_pom_quality()
	return float(val) if val != null else -1.0


func _shader_compiles_cleanly(code: String) -> bool:
	var probe := Shader.new()
	probe.code = code + "\nuniform float compiled_pom_probe;\n"
	return probe.get_shader_uniform_list().any(func(row: Dictionary) -> bool: return row.name == "compiled_pom_probe")


func _strip_comments(code: String) -> String:
	var block_re := RegEx.create_from_string("/\\*[\\s\\S]*?\\*/")
	var line_re := RegEx.create_from_string("//[^\\n]*")
	return line_re.sub(block_re.sub(code, " ", true), "", true)


func _assigns_vertex(code: String) -> bool:
	var re := RegEx.create_from_string("(?m)\\bVERTEX\\s*([+\\-*/]?=)(?!=)")
	return re.search(_strip_comments(code)) != null


func _has_l42_cell_plus_one(code: String) -> bool:
	var clean := _strip_comments(code)
	var cell_re := RegEx.create_from_string("\\b(\\w+)\\s*=\\s*floor\\s*\\(")
	var cells: Array[String] = []
	for hit in cell_re.search_all(clean):
		var name := hit.get_string(1)
		if not cells.has(name):
			cells.append(name)
	if cells.is_empty():
		return false
	var beside := RegEx.create_from_string("\\b(?:" + "|".join(cells) + ")\\s*\\+\\s*(?:1\\.0\\b|vec[234]\\s*\\()")
	var hash_re := RegEx.create_from_string("\\b\\w*(?:hash|grain|dice|noise|rand)\\w*\\s*\\(([^\\n;]+)")
	for hit in hash_re.search_all(clean):
		if beside.search(hit.get_string(1)) != null:
			return true
	return false


func _has_l43_normal_slope(code: String) -> bool:
	var clean := _strip_comments(code)
	var noise_re := RegEx.create_from_string("\\b\\w*(?:hash|grain|dice|noise|patch|fbm|rand|voronoi|cellular)\\w*\\s*\\(|\\btexture(?!Size)\\w*\\s*\\(")
	var slope_re := RegEx.create_from_string("\\bdFd[xy](?:Coarse|Fine)?\\s*\\(([^)]*)\\)")
	var assign_re := RegEx.create_from_string("\\b(\\w+)(?:\\.\\w+)?\\s*(?:[+\\-*/]?=)(?!=)\\s*([^;]+);")
	var normal_re := RegEx.create_from_string("\\bNORMAL\\w*\\s*=")
	for block: String in _top_level_blocks(clean):
		if normal_re.search(block) == null:
			continue
		var tainted := {}
		var assigns := assign_re.search_all(block)
		var grew := true
		while grew:
			grew = false
			for hit in assigns:
				var lhs := hit.get_string(1)
				if tainted.has(lhs) or lhs.begins_with("NORMAL"):
					continue
				var rhs := slope_re.sub(hit.get_string(2), "slope()", true)
				if noise_re.search(rhs) != null or _uses_any(rhs, tainted):
					tainted[lhs] = true
					grew = true
		for hit in slope_re.search_all(block):
			var arg := hit.get_string(1)
			if noise_re.search(arg) != null or _uses_any(arg, tainted):
				return true
	return false


func _top_level_blocks(code: String) -> Array[String]:
	var out: Array[String] = []
	var depth := 0
	var start := 0
	for i in code.length():
		var ch := code.substr(i, 1)
		if ch == "{":
			depth += 1
		elif ch == "}":
			depth -= 1
			if depth == 0:
				out.append(code.substr(start, i - start + 1))
				start = i + 1
	return out


func _uses_any(text: String, names: Dictionary) -> bool:
	for name: String in names:
		var re := RegEx.create_from_string("\\b" + name + "\\b")
		if re.search(text) != null:
			return true
	return false
