extends RefCounted

const BOUNDS := &"local_collision_bounds"
const TRIANGLES := &"points_are_triangles"
const STATIC_SEALED := &"static_shapes_sealed"


static func of(shape: Shape3D) -> AABB:
	if shape is BoxShape3D:
		return AABB(-shape.size * 0.5, shape.size)
	if shape is CylinderShape3D:
		var half: Vector3 = Vector3(shape.radius, shape.height * 0.5, shape.radius)
		return AABB(-half, half * 2.0)
	if shape is SphereShape3D:
		var half: Vector3 = Vector3.ONE * shape.radius
		return AABB(-half, half * 2.0)
	if shape.has_meta(BOUNDS):
		return shape.get_meta(BOUNDS)
	if shape is ConvexPolygonShape3D:
		return vertices(shape.points)
	if shape is ConcavePolygonShape3D:
		return vertices(shape.get_faces())
	return shape.get_debug_mesh().get_aabb()


static func vertices(points: PackedVector3Array) -> AABB:
	if points.is_empty():
		return AABB()
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	return box


static func remember(shape: Shape3D, box: AABB) -> void:
	shape.set_meta(BOUNDS, box)
	shape.changed.connect(shape.remove_meta.bind(BOUNDS), CONNECT_ONE_SHOT)


# A closed body whose points are the triangles of its mesh, three by three. Finding them again from many corners takes seconds.
static func closed_mesh(faces: PackedVector3Array) -> ConvexPolygonShape3D:
	var shape := ConvexPolygonShape3D.new()
	shape.points = faces
	shape.set_meta(TRIANGLES, true)
	return shape


static func faces_of(shape: Shape3D) -> PackedVector3Array:
	if shape is ConcavePolygonShape3D:
		return shape.get_faces()
	return shape.points if shape.has_meta(TRIANGLES) else PackedVector3Array()


## The corners whose faces somebody has to search for, or none: a closed mesh brings its faces along.
static func corners_to_search(shape: Shape3D) -> PackedVector3Array:
	var convex := shape as ConvexPolygonShape3D
	return PackedVector3Array() if convex == null or convex.has_meta(TRIANGLES) else convex.points


static func seal_static(body: PhysicsBody3D) -> void:
	body.set_meta(STATIC_SEALED, true)


static func is_sealed(body: PhysicsBody3D) -> bool:
	return body.has_meta(STATIC_SEALED)
