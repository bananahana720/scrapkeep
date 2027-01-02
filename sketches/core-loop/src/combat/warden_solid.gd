extends RefCounted

# What a ball meets on a dressed Warden: simple shapes on the bones of his picture, so a finger that folds or a lens
# that drops takes its shape along. A mounting without a row keeps the plain drum.
# Row: bone, centre in the bone's space, size, turn in degrees about the bone's Y.
# Size: a number is a ball's radius and swells with the bone, a Vector2 a drum (radius, height) along the bone's Z, a Vector3 a box,
# a list of Vector2 a body turned about the bone's Y, each entry a radius and its height.
# A last number cuts its front and back flat at that depth along the bone's Z, and then it swells too.
# Keep a drum upright and tilted parts boxes: ExceptionHold.clear_of reads a drum as standing.
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const HAND := [
	["Lens", Vector3(0.0, 0.0, 0.08), [Vector2(0.95, -1.38), Vector2(1.5, -0.9), Vector2(1.78, 0.0), Vector2(1.6, 1.28)], 0.0, 1.45],
	["LensMount", Vector3(0.0, 0.0, 3.27), Vector2(0.29, 3.5), 0.0],
	["Stalk2", Vector3(0.0, 0.0, 1.34), Vector2(0.88, 5.32), 0.0],
	["Stalk1", Vector3(0.0, 0.0, 1.2), Vector2(0.86, 5.6), 0.0],
	["Hand", Vector3(0.0, 0.0, -0.2), Vector2(1.75, 2.2), 0.0],
	["Palm", Vector3(0.0, 1.28, 0.2), Vector3(6.8, 5.0, 0.7), 14.7],
	["Palm", Vector3(0.0, -2.0, 0.2), Vector3(4.8, 1.7, 0.7), 14.7],
	["Finger0_0", Vector3(0.0, 1.45, 0.0), Vector3(0.9, 3.4, 0.4), 0.0],
	["Finger0_1", Vector3(0.0, 1.3, 0.0), Vector3(0.84, 2.8, 0.36), 0.0],
	["Finger0_2", Vector3(0.0, 1.15, 0.0), Vector3(0.78, 2.6, 0.34), 0.0],
	["Finger1_0", Vector3(0.0, 1.6, 0.0), Vector3(0.9, 3.7, 0.4), 0.0],
	["Finger1_1", Vector3(0.0, 1.4, 0.0), Vector3(0.84, 3.0, 0.36), 0.0],
	["Finger1_2", Vector3(0.0, 1.25, 0.0), Vector3(0.78, 2.8, 0.34), 0.0],
	["Finger2_0", Vector3(0.0, 1.45, 0.0), Vector3(0.9, 3.4, 0.4), 0.0],
	["Finger2_1", Vector3(0.0, 1.3, 0.0), Vector3(0.84, 2.8, 0.36), 0.0],
	["Finger2_2", Vector3(0.0, 1.15, 0.0), Vector3(0.78, 2.6, 0.34), 0.0],
	["Finger3_0", Vector3(0.0, 1.2, 0.0), Vector3(0.9, 2.9, 0.4), 0.0],
	["Finger3_1", Vector3(0.0, 1.1, 0.0), Vector3(0.84, 2.3, 0.36), 0.0],
	["Finger3_2", Vector3(0.0, 1.0, 0.0), Vector3(0.78, 2.2, 0.34), 0.0],
	["Thumb_1", Vector3(0.18, -0.4, 0.12), Vector3(0.7, 1.25, 0.6), 0.0],
	["Thumb_2", Vector3(0.09, -0.45, 0.07), Vector3(0.6, 1.3, 0.5), 0.0],
]
# Halfway between the hive with all its rings and the bare hull, so it fits both and a ring that falls off hits nobody.
const HIVE := [
	["Hull", Vector3(0.0, -0.4, 0.0), [Vector2(0.6, 0.1), Vector2(2.1, 0.5), Vector2(3.0, 2.5), Vector2(3.3, 3.6), Vector2(3.3, 4.4),
		Vector2(2.95, 5.4), Vector2(2.4, 6.3), Vector2(1.5, 7.1), Vector2(0.6, 7.5)], 0.0],
]
# The small drones that crawl over the hull have bones of their own. Only their backs stand out of it. One that flies off
# as he charges is no body to run into: its solid is gone until it sits on the hull again.
const DRONES := 8
const SITS_M := 0.25
const DRONE := ["Drone%d", Vector3(0.0, -0.12, 0.1), Vector3(0.8, 0.6, 0.76), 0.0]
const NECK := ["Yoke", Vector3.ZERO, [Vector2(1.2, -0.95), Vector2(0.9, 0.15), Vector2(0.35, 0.95)], 0.0]
# Its shells, which make a wheel when it curls. A ball meets the same shape by sums (warden_glaze.gd), shots meet these.
const SHELLS := [
	["Head", Vector3(0.0, 0.0, 0.7), Vector3(2.0, 1.7, 2.9), 0.0],
	["Chest", Vector3(0.0, -0.8, 0.2), Vector3(3.8, 2.7, 2.4), 0.0],
	["S3", Vector3(0.0, -0.8, 0.0), Vector3(3.8, 2.6, 3.8), 0.0],
	["Hips", Vector3(0.0, -0.8, -0.1), Vector3(3.8, 2.7, 2.2), 0.0],
	["Tail2", Vector3(0.0, -0.1, 0.0), Vector3(1.7, 1.3, 2.4), 0.0],
]
const SIDES := 16
# In the Pit he waits under the deck and his neck comes up through its lid. A solid one would ram a ball that crosses it.
const ROWS := {"under_island": HAND, "spires": HAND, "headframe": HIVE, "sinkhole": HIVE + [NECK], "yard": SHELLS}

# A bone of the picture drawn smaller than this, as a squared share of its size, is gone.
const GONE := 0.0001

var _body: CharacterBody3D
var _skeleton: Skeleton3D
var _parts: Array[Dictionary] = []
var _flock: Skeleton3D


static func fits(mounting: String, skeleton: Skeleton3D) -> bool:
	return skeleton != null and ROWS.has(mounting) and ROWS[mounting].all(func(row): return skeleton.find_bone(row[0]) >= 0)


func _init(body: CharacterBody3D, mounting: String, skeleton: Skeleton3D) -> void:
	_body = body
	_skeleton = skeleton
	for row in ROWS[mounting]:
		_add(skeleton, row)
	if HIVE[0] in ROWS[mounting]:
		for other: Skeleton3D in body.find_children("*", "Skeleton3D", true, false):
			if other.find_bone(DRONE[0] % 0) >= 0:
				_flock = other
		for i in DRONES if _flock != null else 0:
			_add(_flock, [DRONE[0] % i] + DRONE.slice(1))
	follow()


func _add(skeleton: Skeleton3D, row: Array) -> void:
	var size = row[2]
	var turn := Basis(Vector3.UP, deg_to_rad(row[3]))
	if size is Vector2:
		turn = Basis(Vector3.RIGHT, PI * 0.5)
	var shape := _shape(size, row[4] if row.size() > 4 else INF)
	_parts.append({"skeleton": skeleton, "bone": skeleton.find_bone(row[0]), "at": Transform3D(turn, row[1]), "shape": shape,
		"size": size, "flat": row[4] if row.size() > 4 else INF, "swells": size is float or row.size() > 4, "swell": 1.0, "gone": false, "rings": size if size is Array else [],
		"owner": Footprint.mount(_body, Vector3.ZERO, shape)})


func release() -> void:
	for part in _parts:
		_body.remove_shape_owner(part.owner)
	_parts.clear()


func follow() -> void:
	if not is_instance_valid(_skeleton) or not _skeleton.is_inside_tree():
		return
	var to_body := _body.global_transform.affine_inverse() * _skeleton.global_transform
	var flock_to_body := _body.global_transform.affine_inverse() * _flock.global_transform if is_instance_valid(_flock) else to_body
	for part in _parts:
		var skeleton: Skeleton3D = part.skeleton
		var pose: Transform3D = (to_body if skeleton == _skeleton else flock_to_body) * skeleton.get_bone_global_pose(part.bone)
		# What is torn off him is no body to run into. The small drones have a rule of their own below.
		if skeleton == _skeleton:
			part.gone = pose.basis.x.length_squared() < GONE
			if part.gone != _body.is_shape_owner_disabled(part.owner):
				_body.shape_owner_set_disabled(part.owner, part.gone)
			if part.gone:
				continue
		if part.swells:
			_swell(part, absf(pose.basis.get_scale().x))
		pose = Transform3D(pose.basis.orthonormalized(), pose.origin) * (part.at as Transform3D)
		if not _body.shape_owner_get_transform(part.owner).is_equal_approx(pose):
			_body.shape_owner_set_transform(part.owner, pose)
		if skeleton == _flock:
			var off := not _sits(pose.origin)
			if off != _body.is_shape_owner_disabled(part.owner) and (off or not _on_the_ball(pose, part.size)):
				_body.shape_owner_set_disabled(part.owner, off)


# The hull comes first among the parts, so it is already where it is drawn.
func _sits(at: Vector3) -> bool:
	var inner := _body.shape_owner_get_transform(_parts[0].owner).affine_inverse() * at
	return _on_rings(inner, _parts[0].rings).distance_to(inner) <= SITS_M


# A solid that came back inside the ball would push it, so a drone that sits down waits until the ball is out of its place.
func _on_the_ball(pose: Transform3D, size: Vector3) -> bool:
	var target: Node3D = _body.get("target")
	if not is_instance_valid(target) or not target.has_method("ball_position"):
		return false
	var ball: Vector3 = target.call("ball_position")
	var inner := (_body.global_transform * pose).affine_inverse() * ball
	return inner.distance_to(inner.clamp(size * -0.5, size * 0.5)) < Tuning.RADIUS


static func _swell(part: Dictionary, factor: float) -> void:
	if absf(part.swell - factor) <= 0.015:
		return
	part.swell = factor
	if part.shape is SphereShape3D:
		part.shape.radius = part.size * factor
		return
	var rings: Array = part.size
	part.rings = rings.map(func(ring: Vector2) -> Vector2: return ring * factor)
	part.shape.points = _turned(part.rings, part.flat * factor)


# Where this bone of the picture is now.
func place_of(bone: String) -> Transform3D:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone(bone))


# The point of the picture nearest to this one, or INF without a part. A point inside a part is its own nearest.
# The small drones don't count: a ball that passes near would come closest at each of them in turn, and a fight counts
# a near miss once, where it is closest.
func nearest(point: Vector3) -> Vector3:
	var best := Vector3.INF
	for part in _parts:
		if part.gone or part.skeleton != _skeleton:
			continue
		var place: Transform3D = _body.global_transform * _body.shape_owner_get_transform(part.owner)
		var local := place.affine_inverse() * point
		var shape: Shape3D = part.shape
		var on := local
		if shape is BoxShape3D:
			on = local.clamp(-shape.size * 0.5, shape.size * 0.5)
		elif shape is CylinderShape3D:
			var flat := Vector2(local.x, local.z).limit_length(shape.radius)
			on = Vector3(flat.x, clampf(local.y, -shape.height * 0.5, shape.height * 0.5), flat.y)
		elif shape is SphereShape3D:
			on = local.limit_length(shape.radius)
		elif not part.rings.is_empty():
			on = _on_rings(local, part.rings)
			on.z = clampf(on.z, -part.flat * part.swell, part.flat * part.swell)
		var spot := place * on
		if spot.distance_squared_to(point) < best.distance_squared_to(point):
			best = spot
	return best


# The same for a turned body: its outline is flat, a distance from the axis and a height.
static func _on_rings(local: Vector3, rings: Array) -> Vector3:
	var axis := Vector2(local.x, local.z)
	var at := Vector2(axis.length(), local.y)
	var outline := PackedVector2Array([Vector2(0.0, rings[0].y)])
	outline.append_array(PackedVector2Array(rings))
	outline.append(Vector2(0.0, rings[-1].y))
	if Geometry2D.is_point_in_polygon(at, outline):
		return local
	var best := Vector2.INF
	for i in outline.size() - 1:
		var on := Geometry2D.get_closest_point_to_segment(at, outline[i], outline[i + 1])
		if on.distance_squared_to(at) < best.distance_squared_to(at):
			best = on
	var out := axis.normalized() * best.x
	return Vector3(out.x, best.y, out.y)


static func _shape(size, flat := INF) -> Shape3D:
	if size is Array:
		var turned := ConvexPolygonShape3D.new()
		turned.points = _turned(size, flat)
		return turned
	if size is Vector3:
		var box := BoxShape3D.new()
		box.size = size
		return box
	if size is Vector2:
		var drum := CylinderShape3D.new()
		drum.radius = size.x
		drum.height = size.y
		return drum
	var ball := SphereShape3D.new()
	ball.radius = size
	return ball


static func _turned(rings: Array, flat := INF) -> PackedVector3Array:
	var points := PackedVector3Array()
	for ring: Vector2 in rings:
		for k in SIDES:
			var point := Vector3(ring.x, ring.y, 0.0).rotated(Vector3.UP, k * TAU / SIDES)
			points.append(Vector3(point.x, point.y, clampf(point.z, -flat, flat)))
	return points
