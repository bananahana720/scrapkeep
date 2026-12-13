extends RefCounted

const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


static func set_atlas_quadrants(material: BaseMaterial3D, top_left: Color, top_right: Color,
		bottom_left: Color, bottom_right: Color) -> void:
	material.set_meta("horde_quadrants", PackedColorArray([
		top_left.srgb_to_linear(), top_right.srgb_to_linear(),
		bottom_left.srgb_to_linear(), bottom_right.srgb_to_linear(),
	]))


func capture(pivot: Node3D) -> ArrayMesh:
	for node in pivot.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or not _visible_part(part, pivot):
			continue
		var xf := EnemyModelKit.local_transform(part, pivot)
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface)
			var tint := Color.WHITE
			var painted := true
			var quadrants: PackedColorArray
			if mat is BaseMaterial3D:
				if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					continue
				tint = mat.albedo_color
				painted = mat.vertex_color_use_as_albedo
				if mat.has_meta("horde_quadrants"):
					quadrants = mat.get_meta("horde_quadrants")
			elif mat is ShaderMaterial:
				var paint = mat.get_shader_parameter("base_albedo")
				if paint is Color:
					tint = paint
					painted = bool(mat.get_shader_parameter("use_vertex_color"))
			add_surface(part.mesh, surface, xf, tint, painted, quadrants)
	return bake()


func _visible_part(part: Node, pivot: Node3D) -> bool:
	while part != null and part != pivot:
		if part is Node3D and not part.visible:
			return false
		part = part.get_parent()
	return true


func add_surface(mesh: Mesh, surface: int, xf: Transform3D, tint: Color, painted := false,
		quadrants := PackedColorArray()) -> void:
	if not mesh is PrimitiveMesh and not mesh is ArrayMesh:
		return
	if mesh is ArrayMesh and mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
		return
	var arrays := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if points.is_empty() or arrays[Mesh.ARRAY_NORMAL] == null:
		return
	var offset := _vertices.size()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	_vertices.append_array(xf * points)
	_normals.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * normals)
	var color := tint.srgb_to_linear()
	var pigments := PackedColorArray()
	if not quadrants.is_empty() and arrays[Mesh.ARRAY_TEX_UV] != null:
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		pigments.resize(uv.size())
		for i in uv.size():
			pigments[i] = quadrants[int(uv[i].x >= 0.5) + 2 * int(uv[i].y >= 0.5)]
	elif painted and arrays[Mesh.ARRAY_COLOR] != null:
		pigments = arrays[Mesh.ARRAY_COLOR]
		if tint != Color.WHITE:
			for i in pigments.size():
				pigments[i] *= color
	else:
		pigments.resize(points.size())
		pigments.fill(color)
	_colors.append_array(pigments)
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] != null:
		indices = arrays[Mesh.ARRAY_INDEX]
		if offset > 0:
			for i in indices.size():
				indices[i] += offset
	else:
		indices.resize(points.size())
		for i in points.size():
			indices[i] = offset + i
	_indices.append_array(indices)


func bake() -> ArrayMesh:
	if _vertices.is_empty():
		return null
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
