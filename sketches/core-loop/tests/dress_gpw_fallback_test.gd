extends SceneTree

const StageMap := preload("res://src/world/stage_map.gd")
const Palette := preload("res://src/core/palette.gd")
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original_path: String = StageMap.surface_shader_path
	StageMap.surface_shader_path = "res://assets/materials/gpw_missing_shader.gdshader"
	var scene := Node3D.new()
	root.add_child(scene)
	for k in 2:
		StageMap.pylon_wall(scene, Vector3.ZERO, 12.0, 7.0, 0.0)
	_check("stage wall fallback", _old_stripes(scene.get_child(0).get_child(1).material_override, Palette.VERDIGRIS))
	_check("one warning for shared broken path", StageMap._surface_warnings.size() == 1)
	StageMap.surface_shader_path = original_path
	_check("healthy path recovers", StageMap.dressed_surface(Palette.VERDIGRIS, 0, Vector3(12, 7, 1.6)) is ShaderMaterial)
	scene.free()
	print("dress_gpw_fallback_test: " + ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)


func _old_stripes(mat: Material, color: Color) -> bool:
	if not mat is StandardMaterial3D or mat.albedo_texture == null:
		return false
	var image: Image = mat.albedo_texture.get_image()
	return mat.uv1_triplanar and mat.uv1_scale == Vector3(0.25, 0.25, 0.25) and is_equal_approx(mat.roughness, 0.75) and image.get_width() == 64 and image.get_pixel(0, 0).is_equal_approx(color) and image.get_pixel(16, 0).is_equal_approx(Palette.CHARCOAL)


func _check(label: String, ok: bool) -> void:
	if not ok:
		_failures += 1
		print(label + " -> FAIL")
