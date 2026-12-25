extends RefCounted

# Outlines of hunted pairs, flat on the back of the ball: x is right, y is down, thickness points out.
# Both halves share one origin, the middle of the first. The second goes in along the outline of its
# hole with its arm through the first one's mouth, then the first turns a quarter and holds it.

const RING_OUT := 0.18
const RING_IN := 0.11
const MOUTH := 0.062
const KEY_BULB := 0.085
const KEY_ARM := 0.045
const HEAD_FROM := 0.25
const HEAD_TO := 0.565
const HEAD_HALF := 0.155
const HEAD_CUT := 0.075
# The key stands higher, so its arm lies over the ring once that has turned.
const THICK := [0.1, 0.15]
const HOLE_RIM := 0.022
const HOLE_THICK := 0.012
const LINE := 0.03
const DASH := 0.12
const ARC_STEPS := 28

static var _polygons := {}
static var _meshes := {}


static func _reset() -> void:
	_polygons.clear()
	_meshes.clear()


# Side 0 is the open ring, side 1 the block whose arm enters through the ring's mouth.
static func polygon(outline: String, side: int) -> PackedVector2Array:
	var key := "%s:%d" % [outline, side]
	if not _polygons.has(key):
		match outline:
			"bayonet":
				_polygons[key] = _ring() if side == 0 else _key()
			_:
				push_error("pair_shapes: no outline %s" % outline)
				return PackedVector2Array()
	return _polygons[key]


static func half(outline: String, side: int) -> ArrayMesh:
	return _mesh("half:%s:%d" % [outline, side], polygon(outline, side), THICK[side])


# The same half on its own, with its origin in its middle.
static func loose(outline: String, side: int) -> ArrayMesh:
	return _mesh("loose:%s:%d" % [outline, side], _centred(outline, side), THICK[side])


# A dark edge round that half, seen from both faces, so its outline holds against bright rock.
static func loose_edge(outline: String, side: int) -> ArrayMesh:
	var key := "edge:%s:%d" % [outline, side]
	if _meshes.has(key):
		return _meshes[key]
	var mesh := _extruded(_outer(Geometry2D.offset_polygon(_centred(outline, side), HOLE_RIM)), THICK[side] * 0.5)
	mesh.resource_name = "Pair_" + key.replace(":", "_")
	_meshes[key] = mesh
	return mesh


static func _centred(outline: String, side: int) -> PackedVector2Array:
	return Transform2D(0.0, -middle(outline, side)) * polygon(outline, side)


static func middle(outline: String, side: int) -> Vector2:
	var points := polygon(outline, side)
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	return box.get_center()


# The dark floor of a hole, in the exact outline of the half that is missing.
static func hole(outline: String, side: int) -> ArrayMesh:
	return _mesh("hole:%s:%d" % [outline, side], polygon(outline, side), HOLE_THICK)


# The bright edge under that floor.
static func hole_rim(outline: String, side: int) -> ArrayMesh:
	var key := "rim:%s:%d" % [outline, side]
	if _meshes.has(key):
		return _meshes[key]
	return _mesh(key, _outer(Geometry2D.offset_polygon(polygon(outline, side), HOLE_RIM)), HOLE_THICK * 0.6)


# A thin line round the closed pair, pale inside and dark outside, seen from both faces.
static func closed_line(outline: String) -> ArrayMesh:
	var key := "line:%s" % outline
	if _meshes.has(key):
		return _meshes[key]
	var turned := Transform2D(-PI * 0.5, Vector2.ZERO) * polygon(outline, 0)
	var around := _outer(Geometry2D.offset_polygon(_outer(Geometry2D.merge_polygons(turned, polygon(outline, 1))), LINE * 0.5))
	var mesh := ArrayMesh.new()
	_band(mesh, around, 0.0, LINE)
	_band(mesh, around, LINE, LINE * 1.25)
	mesh.resource_name = "Pair_" + key.replace(":", "_")
	_meshes[key] = mesh
	return mesh


# The pair not yet closed, as one line for pair_loop.gdshader: first the outline of `side`, whose middle is the
# origin, then the other half beside it in dashes. The ring is only its outer edge, open at the mouth.
static func open_line(outline: String, side: int) -> ArrayMesh:
	var key := "open:%s:%d" % [outline, side]
	if _meshes.has(key):
		return _meshes[key]
	var to_middle := -middle(outline, side)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for part in 2:
		var at := side if part == 0 else 1 - side
		var points := polygon(outline, at)
		if at == 0:
			_strip(st, points.slice(0, ARC_STEPS + 1), false, to_middle, part)
		else:
			_strip(st, points, true, to_middle, part)
	var mesh := st.commit()
	mesh.resource_name = "Pair_" + key.replace(":", "_")
	_meshes[key] = mesh
	return mesh


static func _strip(st: SurfaceTool, points: PackedVector2Array, closed: bool, shift: Vector2, part: int) -> void:
	var line := points.duplicate()
	if closed:
		line.append(points[0])
	var last := line.size() - 1
	var along := PackedFloat32Array([0.0])
	for i in last:
		along.append(along[i] + line[i].distance_to(line[i + 1]))
	var dashes := roundf(along[last] / DASH) if part == 1 else 0.0
	for i in last:
		for corner: Vector2i in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1)]:
			var n := i + corner.x
			var before := line[n] - line[n - 1] if n > 0 else (line[0] - line[last - 1] if closed else line[1] - line[0])
			var after := line[n + 1] - line[n] if n < last else (line[1] - line[0] if closed else line[last] - line[last - 1])
			var across := (before.normalized() + after.normalized()).normalized().orthogonal()
			across /= maxf(across.dot(after.normalized().orthogonal()), 0.5)
			var way := along[n] / along[last]
			st.set_normal(Vector3(across.x, 0.0, across.y).normalized() * corner.y)
			st.set_uv(Vector2(part + way, corner.y))
			st.set_uv2(Vector2(way * dashes, across.length()))
			st.add_vertex(Vector3(line[n].x + shift.x, 0.0, line[n].y + shift.y))


static func _band(mesh: ArrayMesh, around: PackedVector2Array, from: float, to: float) -> void:
	var inner := PackedVector2Array()
	var outer := PackedVector2Array()
	for i in around.size():
		var before := (around[i] - around[i - 1]).normalized()
		var after := (around[(i + 1) % around.size()] - around[i]).normalized()
		var away := (before + after).orthogonal().normalized()
		inner.append(around[i] + away * from)
		outer.append(around[i] + away * to)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in around.size():
		var j := (i + 1) % around.size()
		var quad := [inner[i], outer[i], outer[j], inner[i], outer[j], inner[j]]
		for flip in 2:
			st.set_normal(Vector3.UP if flip == 0 else Vector3.DOWN)
			for p: Vector2 in quad:
				st.add_vertex(Vector3(p.x, 0.0, p.y))
			quad.reverse()
	st.commit(mesh)


static func _ring() -> PackedVector2Array:
	var points := PackedVector2Array()
	var out := asin(MOUTH / RING_OUT)
	var inner := asin(MOUTH / RING_IN)
	for i in ARC_STEPS + 1:
		points.append(Vector2.RIGHT.rotated(lerpf(out, TAU - out, float(i) / ARC_STEPS)) * RING_OUT)
	for i in ARC_STEPS + 1:
		points.append(Vector2.RIGHT.rotated(lerpf(TAU - inner, inner, float(i) / ARC_STEPS)) * RING_IN)
	return points


static func _key() -> PackedVector2Array:
	var bulb := PackedVector2Array()
	for i in ARC_STEPS:
		bulb.append(Vector2.RIGHT.rotated(TAU * i / ARC_STEPS) * KEY_BULB)
	var arm := PackedVector2Array([Vector2(0.0, -KEY_ARM), Vector2(HEAD_FROM + 0.02, -KEY_ARM),
		Vector2(HEAD_FROM + 0.02, KEY_ARM), Vector2(0.0, KEY_ARM)])
	var low := HEAD_HALF - HEAD_CUT
	var head := PackedVector2Array([Vector2(HEAD_FROM + HEAD_CUT, -HEAD_HALF), Vector2(HEAD_TO - HEAD_CUT, -HEAD_HALF),
		Vector2(HEAD_TO, -low), Vector2(HEAD_TO, low), Vector2(HEAD_TO - HEAD_CUT, HEAD_HALF),
		Vector2(HEAD_FROM + HEAD_CUT, HEAD_HALF), Vector2(HEAD_FROM, low), Vector2(HEAD_FROM, -low)])
	return _outer(Geometry2D.merge_polygons(_outer(Geometry2D.merge_polygons(bulb, arm)), head))


static func _outer(polygons: Array[PackedVector2Array]) -> PackedVector2Array:
	var best := PackedVector2Array()
	for candidate in polygons:
		if not Geometry2D.is_polygon_clockwise(candidate) and candidate.size() > best.size():
			best = candidate
	return best


static func _mesh(key: String, outline: PackedVector2Array, thick: float) -> ArrayMesh:
	if not _meshes.has(key):
		var mesh := _extruded(outline, thick)
		mesh.resource_name = "Pair_" + key.replace(":", "_")
		_meshes[key] = mesh
	return _meshes[key]


# Flat-shaded. A polygon's x stays x, its y becomes z, thickness grows along +y.
static func _extruded(outline: PackedVector2Array, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var cap := Geometry2D.triangulate_polygon(outline)
	for i in range(0, cap.size(), 3):
		var tri: Array[Vector2] = [outline[cap[i]], outline[cap[i + 1]], outline[cap[i + 2]]]
		if (tri[1] - tri[0]).cross(tri[2] - tri[0]) < 0.0:
			tri.reverse()
		for p: Vector2 in tri:
			st.add_vertex(Vector3(p.x, thick, p.y))
		tri.reverse()
		for p: Vector2 in tri:
			st.add_vertex(Vector3(p.x, 0.0, p.y))
	var turn := -1 if Geometry2D.is_polygon_clockwise(outline) else 1
	for i in outline.size():
		var a := outline[i]
		var b := outline[posmod(i + turn, outline.size())]
		var low_a := Vector3(a.x, 0.0, a.y)
		var low_b := Vector3(b.x, 0.0, b.y)
		var up := Vector3.UP * thick
		for v in [low_a, low_b + up, low_a + up, low_a, low_b, low_b + up]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()
