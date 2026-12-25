extends RefCounted

# Local centre above ground and box size or cylinder (radius, height), in metres. Keep the fighting radius and
# primary capsule independent of the low parts that the rolling ball can catch.
# A leader scales about its feet. Keep the undersides in reach of a rolling
# ball even when the rest of the tool rises above it, and off the ground: the capsule carries the machine. A long box at
# the ground rests on its two ends in a hollow and holds the wheels off it.
const PARTS := {
	"miniboss": [
		[Vector3(-2.45, 0.78, -0.25), Vector3(1.12, 1.35, 1.48)],
		[Vector3(2.45, 0.78, -0.25), Vector3(1.12, 1.35, 1.48)],
	],
	# Catch the suspended disc on +Z and the rear cart body on -Z.
	"mag_trapper": [
		[Vector3(0, 1.29, 1.94), Vector3(2.64, 0.58, 2.64)],
		[Vector3(0, 1.02, -0.64), Vector3(2.08, 1.57, 2.14)],
	],
	# Hull only; thin overhanging davit and harpoon stay free.
	"hooker": [[Vector3(0.05, 1.15, -0.27), Vector3(2.24, 1.70, 2.81)]],
	# Hull only; the tilted flap box is mounted and toggled by ramp_flipper via MachineBody.lend.
	"ramp_flipper": [[Vector3(0, 0.785, -0.41), Vector3(2.38, 0.97, 3.14)]],
	# Stand only; the three hanging lamps stay free.
	"lamp_swarm": [[Vector3(0, 1.12, -0.24), Vector3(2.10, 1.65, 1.85)]],
	"netcaster": [[Vector3(0, 1.55, -0.24), Vector3(2.72, 0.64, 0.54)]],
	"plated_brute": [
		[Vector3(0, 1.15, 0.28), Vector3(3.13, 1.85, 1.75)],
		[Vector3(0, 1.03, 1.25), Vector3(1.8, 1.59, 0.48)],
	],
	"jolt_layer": [[Vector3(0, 1.53, -0.86), Vector3(0.38, 0.6, 0.44)]],
	# The tracks, the hull that hangs out over both of their ends, and its bow. The cab stays free: a box that high on ground
	# that slopes catches under roofs the machine has to pass. The hull reaches a little lower than it is drawn: at a
	# leader's size it would begin over the middle of the ball, press it down and make it leap. Swinging boom and floats
	# are tracked/popped separately.
	"boom_tender": [
		[Vector3(0, 0.74, 0.02), Vector3(2.36, 0.88, 2.44)],
		[Vector3(0, 0.995, 0.11), Vector3(1.92, 0.89, 3.02)],
		[Vector3(0, 1.13, -1.52), Vector3(1.92, 0.37, 0.24)],
	],
	"linker": [
		[Vector3(-0.8, 1.55, 0), Vector3(0.6, 0.44, 0.28)],
		[Vector3(1.73, 1.42, 0.41), Vector3(1.81, 0.48, 0.52)],
	],
	# Hull + hub plus three tapering boxes inside the auger cone so the full drill bit is solid at ball height.
	"drill_crew": [
		[Vector3(0, 1.15, 0.31), Vector3(2.32, 1.70, 3.34)],
		[Vector3(0, 1.02, 2.44), Vector3(0.42, 0.42, 0.92)],
		[Vector3(0, 1.02, 3.40), Vector3(0.24, 0.24, 1.00)],
		[Vector3(0, 1.02, 4.08), Vector3(0.14, 0.14, 0.35)],
	],
	# Hull + skids; overhead crib sits above rolling height and posts stay inside.
	"prop_crew": [[Vector3(0, 0.98, 0.01), Vector3(2.46, 1.36, 2.18)]],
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
	"rogue_crane": [[Vector3(0, 0.35, 0), Vector3(3.8, 0.57, 3.8)]],
	"rogue_skip": [
		[Vector3(0, 0.78, -1.85), Vector3(3.64, 1.31, 1.03)],
		[Vector3(0, 0.82, 2.06), Vector3(4.22, 1.43, 1.15)],
	],
	"rogue_tender": [
		[Vector3(0, 0.57, 0), Vector3(3.5, 0.98, 3.32)],
		[Vector3(0, 2.62, -4.32), Vector3(0.49, 0.49, 5.04)],
	],
}


static func attach(body: CharacterBody3D, kind: String, height: float, factor := 1.0) -> Array[int]:
	var owners: Array[int] = []
	if PARTS.has(kind):
		for part in PARTS[kind]:
			var at: Vector3 = part[0] * factor - Vector3.UP * height
			if part[1] is Vector2:
				var drum := CylinderShape3D.new()
				drum.radius = part[1].x * factor
				drum.height = part[1].y * factor
				owners.append(mount(body, at, drum))
			else:
				owners.append(box(body, at, part[1] * factor))
	if body.has_method("set_parts"):
		_tell_parts(body, kind, height, factor)
	return owners


# The body keeps its parts as plain boxes in its own space, so a shot asks no shape and no node for them.
static func _tell_parts(body: Node3D, kind: String, height: float, factor: float) -> void:
	var boxes: Array[AABB] = []
	var drums: Array[bool] = []
	var far := 0.0
	for part in PARTS.get(kind, []):
		var round_part: bool = part[1] is Vector2
		var half: Vector3 = (Vector3(part[1].x, part[1].y * 0.5, part[1].x) if round_part else part[1] * 0.5) * factor
		var at: Vector3 = part[0] * factor - Vector3.UP * height
		boxes.append(AABB(at - half, half * 2.0))
		drums.append(round_part)
		far = maxf(far, (at.abs() + half).length())
	body.set_parts(boxes, drums, far)


# Where a line first meets one of the body's low parts, INF when it passes them all. `margin` widens the parts, in metres.
static func line_hit(body: Node3D, from: Vector3, to: Vector3, margin: float) -> Vector3:
	var world := body.global_transform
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
	var world := body.global_transform
	var inside := world.affine_inverse() * point
	var boxes: Array[AABB] = body.part_boxes
	for i in boxes.size():
		var half := boxes[i].size * 0.5
		var at := inside - boxes[i].get_center()
		var out: float
		if body.part_drums[i]:
			out = Vector2(maxf(0.0, Vector2(at.x, at.z).length() - half.x), maxf(0.0, absf(at.y) - half.y)).length()
		else:
			out = (at.abs() - half).max(Vector3.ZERO).length()
		best = minf(best, out)
	return best * world.basis.x.length()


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
	body.shape_owner_set_transform(id, Transform3D(Basis.IDENTITY, at))
	return id
