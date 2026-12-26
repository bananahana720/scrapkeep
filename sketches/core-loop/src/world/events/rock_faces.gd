extends RefCounted

# Flat triangles of broken rock, gathered a few at a time: each has its own light, so the paint tells rock from floor by
# the slope of the face. `mesh` makes one surface of each set that holds any.

var _points: Array[PackedVector3Array] = []
var _normals: Array[PackedVector3Array] = []


func _init(sets := 1) -> void:
	for k in sets:
		_points.append(PackedVector3Array())
		_normals.append(PackedVector3Array())


# One triangle as it is turned.
func put(a: Vector3, b: Vector3, c: Vector3, into := 0) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for corner: Vector3 in [a, b, c]:
		_points[into].append(corner)
		_normals[into].append(normal)


# One triangle that is seen from the side `out` points to.
func add(a: Vector3, b: Vector3, c: Vector3, out: Vector3, into := 0) -> void:
	if (c - a).cross(b - a).dot(out) > 0.0:
		put(a, b, c, into)
	else:
		put(a, c, b, into)


func mesh() -> ArrayMesh:
	var made := ArrayMesh.new()
	for k in _points.size():
		if _points[k].is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points[k]
		arrays[Mesh.ARRAY_NORMAL] = _normals[k]
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return made
