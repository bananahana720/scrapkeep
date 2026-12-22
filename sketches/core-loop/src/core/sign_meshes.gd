extends RefCounted

# The sheet-steel and pipe a crew's sign is made of. In core so that whatever carries a sign can
# cut one, whichever layer it lives in.

const Icons := preload("res://src/core/icon_shapes.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")

# Thicker than the real sheet, so the edge-on plate does not shimmer away.
const SHEET_M := 0.07
const PIPE_RADIUS_M := 0.11
const CELLS := 40


# One metre of pipe, centred on its middle.
static func pipe() -> ArrayMesh:
	return PropMeshes.cached_mesh("crew_sign_post", _cut_pipe)


static func _cut_pipe() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, PIPE_RADIUS_M, PIPE_RADIUS_M, 1.0, 8, 0.0)
	return st.commit()


# The outline of an edge-marker glyph as a slab `width` metres across and SHEET_M thick, so the
# sign in the world and the marker at the screen's edge are the same silhouette.
static func plate(glyph: String, width: float) -> ArrayMesh:
	return PropMeshes.cached_mesh("crew_sign_plate:%s:%.2f" % [glyph, width], _cut_plate.bind(glyph, width))


static func _cut_plate(glyph: String, width: float) -> ArrayMesh:
	var key: String = Icons.SHAPES.get(glyph, "disc")
	var values := PackedFloat32Array()
	values.resize((CELLS + 1) * (CELLS + 1))
	var reach := 0.0
	for y in CELLS + 1:
		for x in CELLS + 1:
			var p := Vector2(x, y) * (2.0 / CELLS) - Vector2.ONE
			var d: float = Icons.distance(key, p)
			# The border stays outside the shape, so every outline closes.
			if x == 0 or y == 0 or x == CELLS or y == CELLS:
				d = maxf(d, 0.001)
			values[y * (CELLS + 1) + x] = d
			if d <= 0.0:
				reach = maxf(reach, maxf(absf(p.x), absf(p.y)))
	var grow := width * 0.5 / maxf(reach, 0.1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := SHEET_M * 0.5
	for y in CELLS:
		for x in CELLS:
			var corners: Array[Vector2] = []
			var d: Array[float] = []
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				corners.append((Vector2(x + step.x, y + step.y) * (2.0 / CELLS) - Vector2.ONE) * grow)
				d.append(values[(y + step.y) * (CELLS + 1) + x + step.x])
			var inside: Array[Vector2] = []
			var cut: Array[Vector2] = []
			var leaving_first := false
			for i in 4:
				var j := (i + 1) % 4
				if d[i] <= 0.0:
					inside.append(corners[i])
				if (d[i] <= 0.0) != (d[j] <= 0.0):
					var at := corners[i].lerp(corners[j], d[i] / (d[i] - d[j]))
					if cut.is_empty():
						leaving_first = d[i] <= 0.0
					inside.append(at)
					cut.append(at)
			for i in range(1, inside.size() - 1):
				_face(st, [inside[0], inside[i], inside[i + 1]], half, Vector3.BACK)
				_face(st, [inside[0], inside[i + 1], inside[i]], -half, Vector3.FORWARD)
			# Each cut edge runs from where the walk leaves the shape to where it comes back.
			if not cut.is_empty() and not leaving_first:
				cut.append(cut.pop_front())
			for i in range(0, cut.size() - 1, 2):
				_edge(st, cut[i], cut[i + 1], half)
	return st.commit()


# Godot draws clockwise faces: the corners come counter-clockwise from +z, so flip them here.
static func _face(st: SurfaceTool, points: Array, z: float, normal: Vector3) -> void:
	for i in [0, 2, 1]:
		st.set_normal(normal)
		st.add_vertex(Vector3(points[i].x, points[i].y, z))


# The cut edge from `from` to `to`, walking the shape with its inside on the left.
static func _edge(st: SurfaceTool, from: Vector2, to: Vector2, half: float) -> void:
	var along := to - from
	var out := Vector3(along.y, -along.x, 0.0).normalized()
	var quad := [Vector3(from.x, from.y, half), Vector3(to.x, to.y, half), Vector3(to.x, to.y, -half), Vector3(from.x, from.y, -half)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(out)
		st.add_vertex(quad[i])
