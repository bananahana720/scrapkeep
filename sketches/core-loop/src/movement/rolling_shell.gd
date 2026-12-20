extends RefCounted


static func mesh(radius: float, subdivisions := 4) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in triangles(1.0, subdivisions):
		st.set_normal(n)
		st.set_uv(Vector2(atan2(n.x, n.z) / TAU + 0.5, acos(n.y) / PI))
		st.add_vertex(n * radius)
	st.index()
	return st.commit()


static func triangles(radius: float, subdivisions: int) -> PackedVector3Array:
	var vertices := PackedVector3Array()
	var rim := [Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK]
	for i in 4:
		var j := (i + 1) % 4
		_patch(vertices, radius, Vector3.UP, rim[j], rim[i], subdivisions)
		_patch(vertices, radius, Vector3.DOWN, rim[i], rim[j], subdivisions)
	return vertices


static func _patch(vertices: PackedVector3Array, radius: float, a: Vector3, b: Vector3, c: Vector3, depth: int) -> void:
	if depth == 0:
		vertices.append(a * radius)
		vertices.append(b * radius)
		vertices.append(c * radius)
		return
	var ab := (a + b).normalized()
	var bc := (b + c).normalized()
	var ca := (c + a).normalized()
	_patch(vertices, radius, a, ab, ca, depth - 1)
	_patch(vertices, radius, ab, b, bc, depth - 1)
	_patch(vertices, radius, ca, bc, c, depth - 1)
	_patch(vertices, radius, ab, bc, ca, depth - 1)
