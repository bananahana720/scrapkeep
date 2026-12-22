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
		ClearViewProps.mark(body, 10.0)
	var finish := a.get_active_material(0)
	t.check("body and override share one cutaway", finish is ShaderMaterial and finish == b.material_override)
	if finish is ShaderMaterial:
		t.eq("ride clears the whole lens", finish.get_shader_parameter("clear_m"), 10.0)
		t.eq("other props keep the sightline cut", ClearViewProps.material(paint).get_shader_parameter("clear_m"), 0.0)
		t.check("paint survives", finish.get_shader_parameter("paint") == Color.SALMON
			and finish.get_shader_parameter("triplanar") and finish.get_shader_parameter("vertex_paint"))
	ClearViewProps.mark(a)
	t.check("mark twice leaves paint alone", finish == a.get_active_material(0))
	t.check("unmarked mesh and physical body stay intact", shared.material == paint and body.collision_layer == 1
		and a.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	t.check("leave transparent paint alone", ClearViewProps.material(paint) == paint)
	body.free()
	quit(t.verdict())
