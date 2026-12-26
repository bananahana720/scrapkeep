extends RefCounted

const Tuning := preload("res://src/movement/tuning.gd")

# Local centre above ground and box size or cylinder (radius, height), in metres. Keep the fighting radius and
# primary capsule independent of the low parts that the rolling ball can catch.
# A leader scales about its feet. Keep the undersides in reach of a rolling
# ball even when the rest of the tool rises above it.
# A third entry names a part that is not always there: the body says when through solid_part_out().
const PARTS := {
	"miniboss": [
		[Vector3(-2.45, 0.78, -0.25), Vector3(1.12, 1.35, 1.48)],
		[Vector3(2.45, 0.78, -0.25), Vector3(1.12, 1.35, 1.48)],
	],
	# The cart, and the magnet while it is down: in a blow, and further out with the tail in the air when the blow is
	# spent. Before the blow the magnet hangs with its disc and is hoisted out of the ball's way (machine_body.gd).
	"mag_trapper": [
		[Vector3(0, 1.13, -0.7), Vector3(1.64, 1.24, 1.0)],
		[Vector3(0, 1.13, -1.46), Vector3(1.64, 1.24, 0.52), "tail"],
		[Vector3(0, 1.13, 0.32), Vector3(2.24, 1.24, 1.06)],
		[Vector3(0, 1.0, 2.46), Vector3(1.6, 1.4, 1.5), "magnet_down"],
		[Vector3(0, 1.0, 3.03), Vector3(1.6, 1.4, 1.64), "magnet_spent"],
	],
	# The frame with its drum. The arm with the harpoon has no solid: it swings out of the ball's way (machine_body.gd).
	"hooker": [[Vector3(0, 1.03, -0.2), Vector3(1.84, 1.14, 2.5)]],
	# The wheeled hull, the mast behind it, and the flap it carries in front until it lays it down.
	"ramp_flipper": [
		[Vector3(0, 0.78, 0.08), Vector3(2.36, 0.56, 2.36)],
		[Vector3(0, 0.98, -1.5), Vector3(0.52, 0.96, 0.8)],
		[Vector3(0, 0.82, 0.72), Vector3(3.1, 0.74, 1.5), "flap"],
	],
	"netcaster": [[Vector3(0, 1.55, -0.24), Vector3(2.72, 0.64, 0.54)]],
	"plated_brute": [
		[Vector3(0, 1.15, 0.28), Vector3(3.13, 1.85, 1.75)],
		[Vector3(0, 1.03, 1.25), Vector3(1.8, 1.59, 0.48)],
	],
	"jolt_layer": [[Vector3(0, 1.53, -0.86), Vector3(0.38, 0.6, 0.44)]],
	"boom_tender": [[Vector3(0, 0.76, 0), Vector3(2.27, 1.28, 3.02)]],
	"linker": [
		[Vector3(-0.8, 1.55, 0), Vector3(0.6, 0.44, 0.28)],
		[Vector3(1.73, 1.42, 0.41), Vector3(1.81, 0.48, 0.52)],
	],
	# The hull leans back in the wind-up with its drill in the air. The drill reaches far out in the blow. A part names the
	# poses of the blow it is there in.
	"drill_crew": [
		[Vector3(0, 0.95, -0.08), Vector3(2.16, 0.9, 1.64)],
		[Vector3(0, 0.95, 1.02), Vector3(2.16, 0.9, 0.54), "rest strike spent"],
		[Vector3(0, 0.95, -1.08), Vector3(1.9, 0.9, 0.36), "rest spent windup"],
		[Vector3(0, 0.95, -1.45), Vector3(1.5, 0.9, 0.4), "windup"],
		[Vector3(0, 1.0, 1.8), Vector3(1.1, 0.9, 0.9), "rest spent"],
		[Vector3(0, 1.0, 2.75), Vector3(0.6, 0.6, 1.0), "rest spent"],
		[Vector3(0, 1.0, 3.72), Vector3(0.28, 0.3, 0.94), "rest spent"],
		[Vector3(0, 1.0, 2.2), Vector3(1.2, 0.9, 1.7), "strike"],
		[Vector3(0, 1.0, 3.7), Vector3(0.8, 0.7, 1.3), "strike"],
		[Vector3(0, 1.0, 4.98), Vector3(0.36, 0.4, 1.26), "strike"],
	],
	# Two lamps that hang low at rest, and the three feet of its stand, which turns for a blow. After it the stand hangs
	# over, with a lamp low on one side.
	"lamp_swarm": [
		[Vector3(0.3, 2.05, -1.5), Vector2(0.4, 0.8), "rest"],
		[Vector3(-1.42, 2.1, 0.58), Vector2(0.4, 0.8), "rest"],
		[Vector3(0, 0.7, -0.84), Vector3(0.36, 0.5, 0.36), "rest"],
		[Vector3(-0.73, 0.7, 0.42), Vector3(0.36, 0.5, 0.36), "rest"],
		[Vector3(0.73, 0.7, 0.42), Vector3(0.36, 0.5, 0.36), "rest"],
		[Vector3(-0.84, 0.7, 0), Vector3(0.36, 0.5, 0.36), "windup strike"],
		[Vector3(0.42, 0.7, -0.73), Vector3(0.36, 0.5, 0.36), "windup strike"],
		[Vector3(0.42, 0.7, 0.73), Vector3(0.36, 0.5, 0.36), "windup strike"],
		[Vector3(-0.84, 1.05, -0.92), Vector2(0.4, 0.9), "spent"],
		[Vector3(-0.6, 0.8, 0.6), Vector2(0.4, 0.6), "spent"],
	],
	# The barrel and the wheels. Round, because they go round with the picture: swing_to().
	"chaser": [
		[Vector3(0, 0.95, 0.75), Vector2(0.62, 0.8)],
		[Vector3(-0.7, 0.72, 0.92), Vector2(0.3, 0.5)],
		[Vector3(0.7, 0.72, 0.92), Vector2(0.3, 0.5)],
		[Vector3(-0.78, 0.72, -0.35), Vector2(0.3, 0.5)],
		[Vector3(0.78, 0.72, -0.35), Vector2(0.3, 0.5)],
	],
	# The base and both skids. Its bottom is the base's, above the skids, so slopes do not catch it.
	"prop_crew": [[Vector3(0, 0.695, 0), Vector3(2.22, 1.01, 1.66)]],
	"pit_jaw": [
		[Vector3(0, 0.38, 0.24), Vector2(1.83, 0.66)],
		[Vector3(0, 0.51, -2.94), Vector3(0.95, 0.83, 1.47)],
	],
	"anchor_crew": [
		[Vector3(0, 0.85, 0), Vector2(1.07, 1.05)],
		[Vector3(0, 1.37, -1.08), Vector3(0.81, 0.85, 0.77)],
	],
	"ballast_heavy": [[Vector3(0, 0.84, 0.115), Vector3(3.22, 1.28, 2.62)]],
	"gap_net": [[Vector3(-0.20, 1.13, 0.24), Vector3(3.0, 1.29, 1.68)]],
	"splitter": [[Vector3(0, 1.17, -1.2), Vector3(0.91, 0.91, 0.55)]],
	"splitter_pod": [[Vector3(0, 0.98, 0.07), Vector2(1.02, 0.89)]],
	"rogue_crane": [[Vector3(0, 0.33, 0), Vector3(3.84, 0.62, 4.2)]],
	"rogue_skip": [
		[Vector3(0, 0.78, -1.85), Vector3(3.64, 1.31, 1.03)],
		[Vector3(0, 0.82, 2.06), Vector3(4.22, 1.43, 1.15)],
	],
	"rogue_tender": [
		[Vector3(0, 0.57, 0), Vector3(3.5, 0.98, 3.32)],
		[Vector3(0, 2.62, -4.32), Vector3(0.49, 0.49, 5.04)],
	],
}


# A part that the ground leaves lower than this is let go, and a smaller change of its height than a step is not worth a new shape.
const THIN := 0.3
const CUT_STEP := 0.08
# A part that would have to be drawn down further than this from the picture, seen from the ball, is let go instead.
const LEVEL_MOST := 0.4


static func attach(body: CharacterBody3D, kind: String, height: float, factor := 1.0) -> Array[int]:
	var owners: Array[int] = []
	if PARTS.has(kind):
		for part in PARTS[kind]:
			var solid := _levelled(_part_box(part, height, factor), height, 1.0)
			var shape: Shape3D = CylinderShape3D.new() if part[1] is Vector2 else BoxShape3D.new()
			owners.append(mount(body, solid.get_center(), shape))
			if shape is CylinderShape3D:
				shape.radius = solid.size.x * 0.5
			_shape_to(body, owners[-1], solid)
			body.shape_owner_set_disabled(owners[-1], solid.size.y < THIN * factor)
	if body.has_method("set_parts"):
		_tell_parts(body, kind, height, factor)
	return owners


static func has_loose_parts(kind: String) -> bool:
	return PARTS.get(kind, []).any(func(part: Array) -> bool: return part.size() > 2)


# Makes solid what is there and lets go of what is not. A part that comes back waits until the ball at
# `ball` is `clear` metres away from it, so it never appears inside the ball. Of a part that hangs into a hillside
# only what is above the ground is solid, or the hill would lift the machine off its wheels.
static func refit(body: CharacterBody3D, kind: String, height: float, owners: Array[int], ball: Vector3, clear: float, turn: int) -> void:
	var changed := false
	# Asking for the ground is the dear part, so a part that stays out is measured when it is its turn.
	for i in owners.size():
		var part: Array = PARTS[kind][i]
		if part.size() < 3:
			continue
		var above := _levelled(_part_box(part, height, 1.0), height, body.global_basis.y.length())
		var out: bool = above.size.y < THIN or body.solid_part_out(part[2])
		var was_out := body.is_shape_owner_disabled(owners[i])
		if out and was_out or not out and not was_out and clear > 0.0 and i != turn % owners.size():
			continue
		if not out:
			var foot := clampf(_ground_under(body, above), above.position.y, above.end.y)
			above = AABB(Vector3(above.position.x, foot, above.position.z), Vector3(above.size.x, above.end.y - foot, above.size.z))
			out = above.size.y < THIN
		var was := _solid_box(body, owners[i])
		if out and was_out or not out and not was_out and absf(was.size.y - above.size.y) < CUT_STEP:
			continue
		var grows := not out and (was_out or above.size.y > was.size.y)
		if grows and _gap_to(above, part[1] is Vector2, _space(body).affine_inverse() * ball) * body.global_basis.x.length() < clear:
			continue
		if not out:
			_shape_to(body, owners[i], above)
		body.shape_owner_set_disabled(owners[i], out)
		changed = true
	if changed:
		_tell_parts(body, kind, height, 1.0, owners)


# The same for the parts that are always there, after the body has changed its size.
static func level(body: CharacterBody3D, kind: String, height: float, owners: Array[int]) -> void:
	for i in owners.size():
		if PARTS[kind][i].size() > 2:
			continue
		var part := _levelled(_part_box(PARTS[kind][i], height, 1.0), height, body.global_basis.y.length())
		var out := part.size.y < THIN
		if not out:
			_shape_to(body, owners[i], part)
		body.shape_owner_set_disabled(owners[i], out)
	_tell_parts(body, kind, height, 1.0, owners)


static func _shape_to(body: CharacterBody3D, owner: int, part: AABB) -> void:
	var shape := body.shape_owner_get_shape(owner, 0)
	if shape is CylinderShape3D:
		shape.height = part.size.y
	else:
		shape.size = part.size
	_place(body, owner, part.get_center())


# A solid whose edge meets the ball above its middle presses it into the floor, and that stops it. So the solid goes
# down to the ball's middle, and the ball meets a wall. Where the ball would meet that wall too far from the picture,
# there is no solid.
static func _levelled(part: AABB, height: float, size: float) -> AABB:
	var over := (part.position.y + height) * size - Tuning.RADIUS
	if over <= 0.0 or over >= Tuning.RADIUS:
		return part
	if Tuning.RADIUS - sqrt(Tuning.RADIUS * Tuning.RADIUS - over * over) > LEVEL_MOST:
		return AABB(part.position, Vector3(part.size.x, 0.0, part.size.z))
	return AABB(part.position - Vector3(0.0, over / size, 0.0), part.size + Vector3(0.0, over / size, 0.0))


# Whether a part has a solid at all on a body of this size.
static func stands(part: Array, size: float) -> bool:
	return _levelled(_part_box(part, 0.0, 1.0), 0.0, size).size.y >= THIN


# The highest ground under a part, in the body's own space. Under a roof there is no telling, so nothing is cut there.
static func _ground_under(body: CharacterBody3D, part: AABB) -> float:
	if body.ground_height(body.global_position) > body.global_position.y:
		return -INF
	var world := _space(body)
	var over := -INF
	for x: float in [0.0, 0.5, 1.0]:
		for z: float in [0.0, 0.5, 1.0]:
			var at: Vector3 = world * (part.position + part.size * Vector3(x, 0.0, z))
			over = maxf(over, body.ground_height(at) - at.y)
	return part.position.y + over * body.solid_lean.basis.y.y / world.basis.y.length() + CUT_STEP


static func _solid_box(body: CharacterBody3D, owner: int) -> AABB:
	var shape := body.shape_owner_get_shape(owner, 0)
	var size: Vector3 = Vector3(shape.radius * 2.0, shape.height, shape.radius * 2.0) if shape is CylinderShape3D else shape.size
	return AABB(body.solid_lean.affine_inverse() * body.shape_owner_get_transform(owner).origin - size * 0.5, size)


# Every part stands upright in the lean of its body.
static func _place(body: CharacterBody3D, owner: int, at: Vector3) -> void:
	body.shape_owner_set_transform(owner, Transform3D(body.solid_lean.basis, body.solid_lean * at) if "solid_lean" in body else Transform3D(Basis.IDENTITY, at))


# A body's own space as its solid leans in it.
static func _space(body: Node3D) -> Transform3D:
	return body.global_transform * body.solid_lean


# Lays the whole solid of an upright body along the ground it stands on, as its picture lies there (machine_body.gd).
# `up` is the ground's own up in the body's space. The body itself stays upright and stays where it is: the lower end
# of a leaning hull touches the same plane.
static func lean_on(up: Vector3, hull: Shape3D, feet: float) -> Transform3D:
	var turn := Basis(Quaternion(Vector3.UP, up))
	return Transform3D(turn, Vector3.UP * (feet - sink(up, hull)) - turn * (Vector3.UP * feet))


# An upright hull rests on a slope with its uphill edge and hangs over the ground in the middle, this far.
static func sink(up: Vector3, hull: Shape3D) -> float:
	if hull is BoxShape3D:
		return (absf(up.x) * hull.size.x + absf(up.z) * hull.size.z) * 0.5 / up.y
	return hull.radius * (1.0 / up.y - 1.0) if hull is CapsuleShape3D else 0.0


# The hull and the parts go over to this lean together.
static func lean(body: CharacterBody3D, to: Transform3D) -> void:
	var back: Transform3D = body.solid_lean.affine_inverse()
	body.solid_lean = to
	for owner in body.get_shape_owners():
		var at: Vector3 = to * (back * body.shape_owner_get_transform(owner).origin)
		var node := body.shape_owner_get_owner(owner)
		if node is CollisionShape3D:
			node.transform = Transform3D(to.basis, at)
		else:
			body.shape_owner_set_transform(owner, Transform3D(to.basis, at))


# Metres from a point to the nearest solid shape of a leaning body.
static func solid_gap(body: CharacterBody3D, point: Vector3) -> float:
	var inside := _space(body).affine_inverse() * point
	var best := INF
	for owner in body.get_shape_owners():
		if body.is_shape_owner_disabled(owner):
			continue
		var shape := body.shape_owner_get_shape(owner, 0)
		if shape is CapsuleShape3D:
			var at: Vector3 = inside - body.solid_lean.affine_inverse() * body.shape_owner_get_transform(owner).origin
			at.y = maxf(0.0, absf(at.y) - shape.height * 0.5 + shape.radius)
			best = minf(best, maxf(0.0, at.length() - shape.radius))
		elif shape is BoxShape3D or shape is CylinderShape3D:
			best = minf(best, _gap_to(_solid_box(body, owner), shape is CylinderShape3D, inside))
	return best * body.global_basis.x.length()


# Turns round parts about the body's middle to this heading, unless that would press them into the ball at `ball`.
static func swing_to(body: CharacterBody3D, kind: String, height: float, owners: Array[int], yaw: float, ball: Vector3, clear: float) -> bool:
	var inside := _space(body).affine_inverse() * ball
	var size := body.global_basis.x.length()
	var turned: Array[Vector3] = []
	for i in owners.size():
		var at: Vector3 = (PARTS[kind][i][0] as Vector3).rotated(Vector3.UP, yaw) - Vector3.UP * height
		var was := _solid_box(body, owners[i])
		var gap := _gap_to(AABB(at - was.size * 0.5, was.size), true, inside)
		if gap * size < clear and gap < _gap_to(was, true, inside):
			return false
		turned.append(at)
	for i in owners.size():
		_place(body, owners[i], turned[i])
	_tell_parts(body, kind, height, 1.0, owners)
	return true


static func _part_box(part: Array, height: float, factor: float) -> AABB:
	var half: Vector3 = (Vector3(part[1].x, part[1].y * 0.5, part[1].x) if part[1] is Vector2 else part[1] * 0.5) * factor
	return AABB(part[0] * factor - Vector3.UP * height - half, half * 2.0)


# The body keeps its parts as plain boxes in its own space, so a shot asks no shape and no node for them.
static func _tell_parts(body: Node3D, kind: String, height: float, factor: float, owners: Array[int] = []) -> void:
	var boxes: Array[AABB] = []
	var drums: Array[bool] = []
	var far := 0.0
	var rows: Array = PARTS.get(kind, [])
	for i in rows.size():
		var out: bool = not owners.is_empty() and body.is_shape_owner_disabled(owners[i])
		if out and rows[i].size() > 2 and body.solid_part_out(rows[i][2]):
			continue
		# A shot meets the part as it is drawn: never the wall below it, and also one that has no solid for the ball.
		var box_now := _part_box(rows[i], height, factor)
		if not owners.is_empty() and not out:
			var solid := _solid_box(body, owners[i])
			var foot := maxf(box_now.position.y, solid.position.y) if rows[i].size() > 2 else box_now.position.y
			box_now = AABB(Vector3(solid.position.x, foot, solid.position.z), Vector3(solid.size.x, box_now.end.y - foot, solid.size.z))
		boxes.append(box_now)
		drums.append(rows[i][1] is Vector2)
		far = maxf(far, (box_now.get_center().abs() + box_now.size * 0.5).length())
	body.set_parts(boxes, drums, far)


# Where a line first meets one of the body's low parts, INF when it passes them all. `margin` widens the parts, in metres.
static func line_hit(body: Node3D, from: Vector3, to: Vector3, margin: float) -> Vector3:
	var world := _space(body)
	var inside := world.affine_inverse()
	var start := inside * from
	var end := inside * to
	var edge := margin / world.basis.x.length()
	var best := Vector3.INF
	var best_d2 := INF
	var boxes: Array[AABB] = body.part_boxes
	for i in boxes.size():
		var wide := boxes[i].grow(edge)
		var met = start if wide.has_point(start) else wide.intersects_segment(start, end)
		if met == null:
			continue
		if body.part_drums[i]:
			var middle := wide.get_center()
			met = _meet_drum(start - middle, end - middle, wide.size.x * 0.5, wide.size.y * 0.5) + middle
			if not met.is_finite():
				continue
		var d2 := start.distance_squared_to(met)
		if d2 < best_d2:
			best_d2 = d2
			best = met
	return world * best if best_d2 < INF else Vector3.INF


# Geometry3D.segment_intersects_cylinder loses some lines that end inside the drum, so a bolt would land a tick too deep.
static func _meet_drum(from: Vector3, to: Vector3, radius: float, half: float) -> Vector3:
	var way := to - from
	var enter := 0.0
	var leave := 1.0
	if absf(way.y) < 0.000001:
		if absf(from.y) > half:
			return Vector3.INF
	else:
		var low := (-half - from.y) / way.y
		var high := (half - from.y) / way.y
		enter = maxf(enter, minf(low, high))
		leave = minf(leave, maxf(low, high))
	var flat := Vector2(way.x, way.z)
	var start := Vector2(from.x, from.z)
	var a := flat.length_squared()
	var c := start.length_squared() - radius * radius
	if a < 0.000001:
		if c > 0.0:
			return Vector3.INF
	else:
		var b := start.dot(flat)
		var root := b * b - a * c
		if root < 0.0:
			return Vector3.INF
		enter = maxf(enter, (-b - sqrt(root)) / a)
		leave = minf(leave, (-b + sqrt(root)) / a)
	return from + way * enter if enter <= leave else Vector3.INF


# Metres from a point to the nearest low part, 0 inside one, INF for a body without any.
static func gap(body: Node3D, point: Vector3) -> float:
	var best := INF
	var world := _space(body)
	var inside := world.affine_inverse() * point
	var boxes: Array[AABB] = body.part_boxes
	for i in boxes.size():
		best = minf(best, _gap_to(boxes[i], body.part_drums[i], inside))
	return best * world.basis.x.length()


static func _gap_to(part: AABB, round_part: bool, inside: Vector3) -> float:
	var half := part.size * 0.5
	var at := inside - part.get_center()
	if round_part:
		return Vector2(maxf(0.0, Vector2(at.x, at.z).length() - half.x), maxf(0.0, absf(at.y) - half.y)).length()
	return (at.abs() - half).max(Vector3.ZERO).length()


# Metres from a point to the body a shot can hit: the fighting radius round the middle, or a low part if that is nearer.
static func body_gap(body: Node3D, point: Vector3, hull: float) -> float:
	var middle := body.global_position.distance_to(point) - hull
	return minf(middle, gap(body, point)) if "part_boxes" in body else middle


static func box(body: CharacterBody3D, at: Vector3, size: Vector3) -> int:
	var shape := BoxShape3D.new()
	shape.size = size
	return mount(body, at, shape)


static func mount(body: CharacterBody3D, at: Vector3, shape: Shape3D) -> int:
	var id := body.create_shape_owner(body)
	body.shape_owner_add_shape(id, shape)
	_place(body, id, at)
	return id


# Turns one box about a pivot in the body's own space, both for the ball and for a shot.
static func turn_part(body: CharacterBody3D, id: int, part: int, turn: Quaternion, pivot: Vector3, factor: float) -> void:
	var row: Array = PARTS[body.kind][part]
	var size: Vector3 = row[1] * factor
	var at: Vector3 = row[0] * factor - Vector3.UP * body.half_height
	var turned := Transform3D(Basis(turn), pivot + turn * (at - pivot))
	body.shape_owner_set_transform(id, turned)
	body.part_boxes[part] = turned * AABB(size * -0.5, size)
