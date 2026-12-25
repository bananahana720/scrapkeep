extends SceneTree

const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const T := preload("res://tests/support/t.gd")


func _initialize() -> void:
	var t := T.new("clear_view_props_test")
	var body := StaticBody3D.new()
	var shared := BoxMesh.new()
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color.SALMON
	paint.uv1_triplanar = true
	paint.vertex_color_use_as_albedo = true
	shared.material = paint
	var a := MeshInstance3D.new()
	a.mesh = shared
	var b := MeshInstance3D.new()
	b.mesh = shared
	b.material_override = paint
	body.add_child(a)
	body.add_child(b)
	if not T.plant_active("--plant"):
		ClearViewProps.mark(body)
	var finish := a.get_active_material(0)
	t.check("body and override share one cutaway", finish is ShaderMaterial and finish == b.material_override)
	if finish is ShaderMaterial:
		t.check("paint survives", finish.get_shader_parameter("paint") == Color.SALMON
			and finish.get_shader_parameter("triplanar") and finish.get_shader_parameter("vertex_paint"))
	ClearViewProps.mark(a)
	t.check("mark twice leaves paint alone", finish == a.get_active_material(0))
	t.check("unmarked mesh and physical body stay intact", shared.material == paint and body.collision_layer == 1
		and a.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	_keeps_screen_colours(t)
	_keeps_rim(t)
	_lights_both_sides(t)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t.check("leave transparent paint alone", ClearViewProps.material(paint) == paint)
	body.free()
	quit(t.verdict())


# Mesh colours are screen colours only where the paint says so. `-- --plant-colours` loses the flag on the way.
func _keeps_screen_colours(t: T) -> void:
	for flagged: bool in [true, false]:
		var source := StandardMaterial3D.new()
		source.vertex_color_use_as_albedo = true
		source.vertex_color_is_srgb = flagged and not T.plant_active("--plant-colours")
		var finish := ClearViewProps.material(source) as ShaderMaterial
		t.eq("mesh colours stay %s" % ("screen colours" if flagged else "as they were"), finish.get_shader_parameter("vertex_srgb"), flagged)


# Metal rim lighting is carried through when enabled. `-- --plant-rim` drops it on the way.
func _keeps_rim(t: T) -> void:
	for enabled: bool in [true, false]:
		var source := StandardMaterial3D.new()
		source.rim_enabled = enabled and not T.plant_active("--plant-rim")
		source.rim = 0.65
		source.rim_tint = 0.65
		var finish := ClearViewProps.material(source) as ShaderMaterial
		t.near("rim stays %s" % ("on" if enabled else "off"), float(finish.get_shader_parameter("rim")), 0.65 if enabled else 0.0, 0.0001)
		if enabled:
			var tint: Variant = finish.get_shader_parameter("rim_tint")
			t.check("rim tint survives", tint != null and is_equal_approx(tint, 0.65), str(tint))


# A back face turned twice shows its unlit side to the sun: warm planks came out near black.
# `-- --plant-turned` puts the second turn back into the text that is read.
func _lights_both_sides(t: T) -> void:
	var code := (ClearViewProps.material(StandardMaterial3D.new()) as ShaderMaterial).shader.code
	if T.plant_active("--plant-turned"):
		code += "NORMAL = -NORMAL;"
	t.check("both sides can be drawn, and no back face is turned twice",
		code.contains("cull_disabled") and not code.replace(" ", "").contains("NORMAL=-NORMAL"))
