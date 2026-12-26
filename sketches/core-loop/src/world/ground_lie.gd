extends RefCounted

# Lays a drawing down on uneven ground. `laid` gives for a point of the level piece the point where it lies.

const REACH_M := 0.5


static func mesh(source: Mesh, xf: Transform3D, laid: Callable) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for k in verts.size():
			var at := xf * verts[k]
			var lean_x: float = laid.call(at + Vector3.RIGHT * REACH_M).y - laid.call(at + Vector3.LEFT * REACH_M).y
			var lean_z: float = laid.call(at + Vector3.BACK * REACH_M).y - laid.call(at + Vector3.FORWARD * REACH_M).y
			var up := (xf.basis.inverse().transposed() * normals[k]).normalized()
			verts[k] = laid.call(at)
			normals[k] = Vector3(up.x - lean_x * up.y, up.y, up.z - lean_z * up.y).normalized()
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(i, source.surface_get_material(i))
	return out


# Puts the laid drawing in the place of the level one, with the materials it wore. `to_piece` takes the view into the piece.
static func view(shown: MeshInstance3D, to_piece: Transform3D, laid: Callable) -> void:
	var skins := range(shown.mesh.get_surface_count()).map(func(i: int) -> Material: return shown.get_surface_override_material(i))
	shown.mesh = mesh(shown.mesh, to_piece, func(at: Vector3) -> Vector3: return laid.call(at))
	shown.transform = shown.transform * to_piece.affine_inverse()
	for i in skins.size():
		shown.set_surface_override_material(i, skins[i])
