extends RefCounted

const LoosePaint := preload("res://src/core/loose_paint.gd")
const PAINT := preload("res://assets/shaders/clear_view_prop.gdshader")


# Opt in only the dressed body. Shared GLBs and palette paints may also
# appear as pickups, warning lights or distant silhouettes. A caller with many
# pieces of one kind passes the same paints each time, so they share them. A slender
# thing beside the way opens only where it hides the ball itself.
static func mark(root: Node3D, paints := {}, clear_m := 0.0, slender := false) -> void:
	var meshes := root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		meshes.append(root)
	for view: GeometryInstance3D in meshes:
		if view.material_override != null:
			view.material_override = _paint(view.material_override, paints, clear_m, slender)
		elif view is MeshInstance3D and view.mesh != null:
			for i in view.mesh.get_surface_count():
				var source: Material = view.get_active_material(i)
				var finish := _paint(source, paints, clear_m, slender)
				if finish != source:
					view.set_surface_override_material(i, finish)


static func _paint(source: Material, paints: Dictionary, clear_m: float, slender: bool) -> Material:
	if not paints.has(source):
		paints[source] = material(source, clear_m, slender)
	return paints[source]


# Static opaque paint only. Custom shaders include chase_clearance directly.
static func material(source: Material, clear_m := 0.0, slender := false) -> Material:
	if not source is StandardMaterial3D or source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return source
	var mat := ShaderMaterial.new()
	mat.shader = PAINT
	mat.resource_name = source.resource_name
	mat.set_shader_parameter("clear_m", clear_m)
	mat.set_shader_parameter("lens_fade", LoosePaint.WHOLE)
	mat.set_shader_parameter("slender", slender)
	mat.set_shader_parameter("paint", source.albedo_color)
	mat.set_shader_parameter("vertex_paint", source.vertex_color_use_as_albedo)
	mat.set_shader_parameter("vertex_srgb", source.vertex_color_is_srgb)
	mat.set_shader_parameter("glow", source.emission)
	mat.set_shader_parameter("energy", source.emission_energy_multiplier if source.emission_enabled else 0.0)
	mat.set_shader_parameter("rough", source.roughness)
	mat.set_shader_parameter("metal", source.metallic)
	mat.set_shader_parameter("rim", source.rim if source.rim_enabled else 0.0)
	if source.rim_enabled:
		mat.set_shader_parameter("rim_tint", source.rim_tint)
	mat.set_shader_parameter("unlit", source.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)
	mat.set_shader_parameter("double_sided", source.cull_mode == BaseMaterial3D.CULL_DISABLED)
	mat.set_shader_parameter("triplanar", source.uv1_triplanar)
	mat.set_shader_parameter("tile", source.uv1_scale)
	mat.set_shader_parameter("offset", source.uv1_offset)
	mat.set_shader_parameter("pigment", source.albedo_texture)
	mat.set_shader_parameter("grain", source.roughness_texture)
	if source.normal_enabled:
		mat.set_shader_parameter("bumps", source.normal_texture)
		mat.set_shader_parameter("relief", source.normal_scale)
	return mat
