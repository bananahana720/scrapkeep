extends RefCounted

# What a set of meshes covers on screen, rasterised on the CPU into a coarse grid, so it
# works without a renderer. Shader vertex work (billboards, flight, growth) is not run.

const COLS := 160
const ROWS := 90
const MAX_INSTANCES := 128
# Past this many triangles a mesh is finer than the grid, so its corners stand for it.
const DENSE_TRIANGLES := 600
const DENSE_POINTS := 900

static var _faces := {}


static func reset_for_tests() -> void:
	_faces.clear()


static func faces(mesh: Mesh) -> PackedVector3Array:
	if mesh is ImmediateMesh:
		return _read_faces(mesh)
	if not _faces.has(mesh):
		_faces[mesh] = _read_faces(mesh)
	return _faces[mesh]


static func _read_faces(mesh: Mesh) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
			continue
		var raw = arrays[Mesh.ARRAY_VERTEX]
		var verts := PackedVector3Array()
		if raw is PackedVector3Array:
			verts = raw
		elif raw is PackedVector2Array:
			for v in raw:
				verts.append(Vector3(v.x, v.y, 0.0))
		var index = arrays[Mesh.ARRAY_INDEX]
		var primitive := Mesh.PRIMITIVE_TRIANGLES
		if mesh is ArrayMesh:
			primitive = (mesh as ArrayMesh).surface_get_primitive_type(s)
		var order := PackedInt32Array(index) if index != null else PackedInt32Array(range(verts.size()))
		match primitive:
			Mesh.PRIMITIVE_TRIANGLES:
				for i in order:
					out.append(verts[i])
			Mesh.PRIMITIVE_TRIANGLE_STRIP:
				for i in range(2, order.size()):
					out.append_array([verts[order[i - 2]], verts[order[i - 1]], verts[order[i]]])
	return out


# Marks every cell one drawn node covers. Returns false when it draws nothing on screen.
static func paint(node: GeometryInstance3D, cam: Camera3D, cells: Dictionary) -> bool:
	var before := cells.size()
	if node is MultiMeshInstance3D:
		var multi: MultiMesh = (node as MultiMeshInstance3D).multimesh
		if multi == null or multi.mesh == null:
			return false
		var shown := multi.instance_count if multi.visible_instance_count < 0 else multi.visible_instance_count
		for i in mini(shown, MAX_INSTANCES):
			var at: Transform3D = multi.get_instance_transform(i)
			_paint_faces(faces(multi.mesh), node.global_transform * at, cam, cells)
	elif node is MeshInstance3D:
		var mesh: Mesh = (node as MeshInstance3D).mesh
		if mesh == null:
			return false
		_paint_faces(faces(mesh), node.global_transform, cam, cells)
	else:
		_paint_box(node.global_transform, node.get_aabb(), cam, cells)
	return cells.size() > before


static func _paint_box(xf: Transform3D, box: AABB, cam: Camera3D, cells: Dictionary) -> void:
	var span := Rect2()
	var any := false
	for i in 8:
		var at := xf * box.get_endpoint(i)
		if cam.is_position_behind(at):
			continue
		var p := _cell(cam, at)
		span = span.expand(p) if any else Rect2(p, Vector2.ZERO)
		any = true
	if not any:
		return
	span = span.intersection(Rect2(0, 0, COLS, ROWS))
	for y in range(int(span.position.y), int(ceilf(span.end.y))):
		for x in range(int(span.position.x), int(ceilf(span.end.x))):
			cells[y * COLS + x] = true


static func _cell(cam: Camera3D, at: Vector3) -> Vector2:
	var view := cam.get_viewport().get_visible_rect().size
	return cam.unproject_position(at) / view * Vector2(COLS, ROWS)


static func _paint_faces(tris: PackedVector3Array, xf: Transform3D, cam: Camera3D, cells: Dictionary) -> void:
	if tris.size() > DENSE_TRIANGLES * 3:
		for i in range(0, tris.size(), maxi(1, tris.size() / DENSE_POINTS)):
			var at := xf * tris[i]
			if not cam.is_position_behind(at):
				var p := _cell(cam, at)
				if p.x >= 0.0 and p.y >= 0.0 and p.x < COLS and p.y < ROWS:
					cells[int(p.y) * COLS + int(p.x)] = true
		return
	for t in range(0, tris.size() - 2, 3):
		var a := xf * tris[t]
		var b := xf * tris[t + 1]
		var c := xf * tris[t + 2]
		if cam.is_position_behind(a) or cam.is_position_behind(b) or cam.is_position_behind(c):
			continue
		var pa := _cell(cam, a)
		var pb := _cell(cam, b)
		var pc := _cell(cam, c)
		var lo := pa.min(pb).min(pc).max(Vector2.ZERO)
		var hi := pa.max(pb).max(pc).min(Vector2(COLS, ROWS))
		if hi.x <= lo.x or hi.y <= lo.y:
			continue
		for y in range(int(lo.y), int(ceilf(hi.y))):
			for x in range(int(lo.x), int(ceilf(hi.x))):
				if Geometry2D.point_is_inside_triangle(Vector2(x + 0.5, y + 0.5), pa, pb, pc):
					cells[y * COLS + x] = true


static func circle_cells(cam: Camera3D, at: Vector3, radius: float) -> Dictionary:
	var out := {}
	if cam.is_position_behind(at):
		return out
	var mid := _cell(cam, at)
	var edge := _cell(cam, at + cam.global_basis.y * radius)
	var r := mid.distance_to(edge)
	for y in range(maxi(0, int(mid.y - r)), mini(ROWS, int(mid.y + r) + 1)):
		for x in range(maxi(0, int(mid.x - r)), mini(COLS, int(mid.x + r) + 1)):
			if Vector2(x + 0.5, y + 0.5).distance_to(mid) <= r:
				out[y * COLS + x] = true
	return out
