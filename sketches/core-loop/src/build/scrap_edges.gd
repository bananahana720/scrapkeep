extends RefCounted

# Paint breaks where a thing gets hit: at its edges, corners and rims. This tells a scrap piece's paint
# (scrap_paint.gdshaderinc) how far every point of a face is from the sharp edges round it. The piece keeps its shape: the
# same triangles in the same places, each with its own three corners, and in CUSTOM0 the distance in metres to up to four
# edges of its face. A blunt edge counts as farther away than it is. UV2 says how high up the piece it is, 0 to 1.

const NONE_M := 1.0
const SAME_M := 0.0005
const FLAT := 0.999
# How sharp an edge has to be to lose paint, from 0 (flat) to 1 (a right angle).
const SHARP := 0.12
const BLUNT := 0.35


static func of(mesh: Mesh) -> ArrayMesh:
	var from := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = from[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = from[Mesh.ARRAY_INDEX] if typeof(from[Mesh.ARRAY_INDEX]) != TYPE_NIL else PackedInt32Array(range(points.size()))
	var corners := PackedVector3Array()
	for i in order:
		corners.append(points[i])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = corners
	out[Mesh.ARRAY_CUSTOM0] = _distances(corners)
	var normals: PackedVector3Array = from[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = from[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = from[Mesh.ARRAY_TEX_UV]
	var new_normals := PackedVector3Array()
	var new_colors := PackedColorArray()
	var new_uvs := PackedVector2Array()
	var heights := PackedVector2Array()
	var box := mesh.get_aabb()
	for i in order:
		new_normals.append(normals[i])
		new_colors.append(colors[i])
		new_uvs.append(uvs[i])
		heights.append(Vector2((points[i].y - box.position.y) / maxf(box.size.y, SAME_M), 0.0))
	out[Mesh.ARRAY_NORMAL] = new_normals
	out[Mesh.ARRAY_COLOR] = new_colors
	out[Mesh.ARRAY_TEX_UV] = new_uvs
	out[Mesh.ARRAY_TEX_UV2] = heights
	var edged := ArrayMesh.new()
	edged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	edged.surface_set_material(0, mesh.surface_get_material(0))
	return edged


# Four distances for every corner of every triangle. A distance to a line grows evenly over a flat face, so the shader gets
# the right one at every point between the corners.
static func _distances(corners: PackedVector3Array) -> PackedFloat32Array:
	var facing := PackedVector3Array()
	var faces := {}
	var sides := {}
	for t in floori(corners.size() / 3.0):
		var a := corners[t * 3]
		# Godot winds its front faces clockwise.
		var up := (corners[t * 3 + 2] - a).cross(corners[t * 3 + 1] - a).normalized()
		facing.append(up)
		var face := [up.snappedf(0.01), snappedf(up.dot(a), 0.002)]
		if not faces.has(face):
			faces[face] = []
		(faces[face] as Array).append(t)
		for k in 3:
			var side := _side(corners[t * 3 + k], corners[t * 3 + (k + 1) % 3])
			if not sides.has(side):
				sides[side] = []
			(sides[side] as Array).append(t)
	var out := PackedFloat32Array()
	out.resize(corners.size() * 4)
	out.fill(NONE_M)
	for face: Array in faces:
		var edges := _edges_of(faces[face] as Array, corners, facing, sides)
		for t: int in faces[face]:
			_write(out, t, corners, facing[t], edges)
	return out


# The sharp edges of one flat face, each as [from, to, how sharp].
static func _edges_of(face: Array, corners: PackedVector3Array, facing: PackedVector3Array, sides: Dictionary) -> Array[Array]:
	var edges: Array[Array] = []
	for t: int in face:
		for k in 3:
			var a := corners[t * 3 + k]
			var b := corners[t * 3 + (k + 1) % 3]
			var sharp := 0.0
			for other: int in sides[_side(a, b)]:
				if other == t or facing[other].dot(facing[t]) > FLAT:
					continue
				# Only an edge that stands out is hit, not an inner corner.
				var middle := (corners[other * 3] + corners[other * 3 + 1] + corners[other * 3 + 2]) / 3.0
				if facing[t].dot(middle - a) < -SAME_M:
					sharp = maxf(sharp, minf(1.0 - facing[other].dot(facing[t]), 1.0))
			if sharp >= SHARP:
				edges.append([a, b, sharp])
	return edges


# The four nearest edges that have the whole triangle on their inner side.
static func _write(out: PackedFloat32Array, t: int, corners: PackedVector3Array, up: Vector3, edges: Array[Array]) -> void:
	var middle := (corners[t * 3] + corners[t * 3 + 1] + corners[t * 3 + 2]) / 3.0
	var near: Array[Array] = []
	for edge in edges:
		var a: Vector3 = edge[0]
		var b: Vector3 = edge[1]
		# Inwards from an edge that runs the way its own triangle is wound.
		var inwards := (b - a).cross(up).normalized()
		var far := PackedFloat32Array()
		for k in 3:
			far.append(inwards.dot(corners[t * 3 + k] - a))
		if minf(far[0], minf(far[1], far[2])) < -SAME_M:
			continue
		var sharp: float = edge[2]
		near.append([Geometry3D.get_closest_point_to_segment(middle, a, b).distance_to(middle), far, maxf(sharp, BLUNT)])
	near.sort_custom(func(one: Array, two: Array) -> bool: return float(one[0]) < float(two[0]))
	for e in mini(near.size(), 4):
		var far: PackedFloat32Array = near[e][1]
		var sharp: float = near[e][2]
		for k in 3:
			out[(t * 3 + k) * 4 + e] = maxf(far[k], 0.0) / sharp


static func _side(a: Vector3, b: Vector3) -> Array:
	var one := a.snappedf(SAME_M)
	var two := b.snappedf(SAME_M)
	return [one, two] if one < two else [two, one]
