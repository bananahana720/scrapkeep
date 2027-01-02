extends RefCounted

const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


# Keep the small CPU palette with its material. Baking the first distant
# actor can then sample the same paint without a GPU texture readback.
static func set_atlas(material: BaseMaterial3D, palette: Image) -> void:
	material.set_meta("horde_palette", palette)


static func uses_atlas(material: BaseMaterial3D) -> bool:
	return material.has_meta("horde_palette") or material.has_meta("horde_quadrants")


static func set_atlas_quadrants(material: BaseMaterial3D, top_left: Color, top_right: Color,
		bottom_left: Color, bottom_right: Color) -> void:
	material.set_meta("horde_quadrants", PackedColorArray([
		top_left.srgb_to_linear(), top_right.srgb_to_linear(),
		bottom_left.srgb_to_linear(), bottom_right.srgb_to_linear(),
	]))


# A cutout shader on a solid face needs an open rest shape in an opaque batch.
static func set_rest_shape(part: MeshInstance3D, shape: Callable) -> void:
	part.set_meta("horde_rest_shape", shape)


func capture(pivot: Node3D) -> ArrayMesh:
	var machine := pivot.find_child("Machine", true, false)
	if machine != null and machine.has_method("crowd_mesh") and machine.skin != null and machine.skin.visible:
		return machine.crowd_mesh(pivot)
	for node in pivot.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or not _visible_part(part, pivot):
			continue
		var xf := EnemyModelKit.local_transform(part, pivot)
		if part.has_meta("horde_rest_shape"):
			var rest: Callable = part.get_meta("horde_rest_shape")
			add_surface(rest.call(), 0, xf, Color.WHITE, true)
			continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface)
			var tint := Color.WHITE
			var painted := true
			var quadrants: PackedColorArray
			var palette: Image
			if mat is BaseMaterial3D:
				if mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					continue
				tint = mat.albedo_color
				painted = mat.vertex_color_use_as_albedo
				if mat.has_meta("horde_palette"):
					palette = mat.get_meta("horde_palette")
				elif mat.has_meta("horde_quadrants"):
					quadrants = mat.get_meta("horde_quadrants")
			elif mat is ShaderMaterial:
				var paint = mat.get_shader_parameter("base_albedo")
				if paint is Color:
					tint = paint
					painted = bool(mat.get_shader_parameter("use_vertex_color"))
			add_surface(part.mesh, surface, xf, tint, painted, quadrants, palette)
	for node in pivot.find_children("*", "MultiMeshInstance3D", true, false):
		var repeated := node as MultiMeshInstance3D
		if not repeated.top_level and _visible_part(repeated, pivot):
			_capture_tools(repeated, EnemyModelKit.local_transform(repeated, pivot))
	return bake()


# Vents, floats and lamps already share a draw on a single near actor.
# Flatten their rest poses once into the same far surface as its hull.
func _capture_tools(part: MultiMeshInstance3D, xf: Transform3D) -> void:
	var mm := part.multimesh
	if mm == null or mm.mesh == null or mm.transform_format != MultiMesh.TRANSFORM_3D:
		return
	var count := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	for i in count:
		var pose := xf * mm.get_instance_transform(i)
		if is_zero_approx(pose.basis.determinant()):
			continue
		var tint := mm.get_instance_color(i) if mm.use_colors else Color.WHITE
		for surface in mm.mesh.get_surface_count():
			var mat := mm.mesh.surface_get_material(surface) as BaseMaterial3D
			var paint := mat.albedo_color if mat != null else Color.WHITE
			add_surface(mm.mesh, surface, pose, tint * paint, mat == null or mat.vertex_color_use_as_albedo)


func _visible_part(part: Node, pivot: Node3D) -> bool:
	while part != null and part != pivot:
		if part is Node3D and not part.visible:
			return false
		part = part.get_parent()
	return true


func add_surface(mesh: Mesh, surface: int, xf: Transform3D, tint: Color, painted := false,
		quadrants := PackedColorArray(), palette: Image = null) -> void:
	if not mesh is PrimitiveMesh and not mesh is ArrayMesh:
		return
	if mesh is ArrayMesh and mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
		return
	var arrays := mesh.surface_get_arrays(surface)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if points.is_empty() or typeof(arrays[Mesh.ARRAY_NORMAL]) == TYPE_NIL:
		return
	var offset := _vertices.size()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	_vertices.append_array(xf * points)
	_normals.append_array(Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * normals)
	var color := tint.srgb_to_linear()
	var pigments := PackedColorArray()
	if is_instance_valid(palette) and typeof(arrays[Mesh.ARRAY_TEX_UV]) != TYPE_NIL:
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var size := palette.get_size()
		var last := size - Vector2i.ONE
		pigments.resize(uv.size())
		for i in uv.size():
			var at := Vector2i(uv[i] * Vector2(size)).clamp(Vector2i.ZERO, last)
			pigments[i] = palette.get_pixelv(at) * color
	elif not quadrants.is_empty() and typeof(arrays[Mesh.ARRAY_TEX_UV]) != TYPE_NIL:
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		pigments.resize(uv.size())
		for i in uv.size():
			pigments[i] = quadrants[int(uv[i].x >= 0.5) + 2 * int(uv[i].y >= 0.5)]
	elif painted and typeof(arrays[Mesh.ARRAY_COLOR]) != TYPE_NIL:
		pigments = arrays[Mesh.ARRAY_COLOR]
		if tint != Color.WHITE:
			for i in pigments.size():
				pigments[i] *= color
	else:
		pigments.resize(points.size())
		pigments.fill(color)
	_colors.append_array(pigments)
	var indices := PackedInt32Array()
	if typeof(arrays[Mesh.ARRAY_INDEX]) != TYPE_NIL:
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
