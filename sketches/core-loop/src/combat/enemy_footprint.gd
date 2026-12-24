extends RefCounted

# Local centre above ground and box size or cylinder (radius, height), in metres. Keep the fighting radius and
# primary capsule independent of the low parts that the rolling ball can catch.
# A leader scales about its feet. Keep the undersides in reach of a rolling
# ball even when the rest of the tool rises above it.
const PARTS := {
	"miniboss": [
		[Vector3(-2.45, 0.78, -0.25), Vector3(1.12, 1.35, 1.48)],
		[Vector3(2.45, 0.78, -0.25), Vector3(1.12, 1.35, 1.48)],
	],
	# Catch the suspended disc, leaving the wheels to carry the cart up slopes.
	"mag_trapper": [[Vector3(0, 1.26, -1.94), Vector3(2.76, 0.96, 2.12)]],
	"hooker": [[Vector3(0.94, 1.30, 0), Vector3(0.48, 0.85, 0.44)]],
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
	"drill_crew": [
		[Vector3(0, 1.35, 0.22), Vector3(2.22, 1.22, 2.56)],
		[Vector3(0, 0.94, 1.72), Vector3(0.8, 0.95, 0.80)],
		[Vector3(0, 1.56, 2.29), Vector3(0.63, 0.63, 2.24)],
	],
	"prop_crew": [
		[Vector3(0, 0.66, 0.41), Vector3(1.66, 1.08, 0.84)],
		[Vector3(-2.22, 1.59, -2.94), Vector3(0.52, 3.0, 0.52)],
		[Vector3(2.22, 1.59, -2.94), Vector3(0.52, 3.0, 0.52)],
	],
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
		body.set_parts(owners, reach_of(kind, height, factor))
	return owners


static func reach_of(kind: String, height: float, factor := 1.0) -> float:
	var far := 0.0
	for part in PARTS.get(kind, []):
		var half: Vector3 = Vector3(part[1].x, part[1].y * 0.5, part[1].x) if part[1] is Vector2 else part[1] * 0.5
		var at: Vector3 = part[0] * factor - Vector3.UP * height
		far = maxf(far, (at.abs() + half * factor).length())
	return far


# Where a line first meets one of the body's low parts, INF when it passes them all. `margin` widens the parts, in metres.
static func line_hit(body: Node3D, from: Vector3, to: Vector3, margin: float) -> Vector3:
	var best := Vector3.INF
	var best_d2 := INF
	var world := body.global_transform
	var inside := world.affine_inverse()
	var edge := margin / world.basis.x.length()
	for id in body.part_owners:
		if body.is_shape_owner_disabled(id):
			continue
		var at: Vector3 = body.shape_owner_get_transform(id).origin
		var met := _meet(body.shape_owner_get_shape(id, 0), inside * from - at, inside * to - at, edge)
		if met.is_finite():
			var point := world * (met + at)
			var d2 := from.distance_squared_to(point)
			if d2 < best_d2:
				best_d2 = d2
				best = point
	return best


static func _meet(shape: Shape3D, from: Vector3, to: Vector3, edge: float) -> Vector3:
	if shape is BoxShape3D:
		var half: Vector3 = shape.size * 0.5 + Vector3.ONE * edge
		if from.abs() == from.abs().min(half):
			return from
		var met = AABB(-half, half * 2.0).intersects_segment(from, to)
		return met if met != null else Vector3.INF
	var radius: float = shape.radius + edge
	var height: float = shape.height + edge * 2.0
	return _meet_drum(from, to, radius, height * 0.5)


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
	for id in body.part_owners:
		if body.is_shape_owner_disabled(id):
			continue
		var at: Vector3 = inside - body.shape_owner_get_transform(id).origin
		var shape: Shape3D = body.shape_owner_get_shape(id, 0)
		var out: float
		if shape is BoxShape3D:
			out = (at.abs() - shape.size * 0.5).max(Vector3.ZERO).length()
		else:
			out = Vector2(maxf(0.0, Vector2(at.x, at.z).length() - shape.radius), maxf(0.0, absf(at.y) - shape.height * 0.5)).length()
		best = minf(best, out)
	return best * world.basis.x.length()


# Metres from a point to the body a shot can hit: the fighting radius round the middle, or a low part if that is nearer.
static func body_gap(body: Node3D, point: Vector3, hull: float) -> float:
	var middle := body.global_position.distance_to(point) - hull
	return minf(middle, gap(body, point)) if "part_reach" in body else middle


static func box(body: CharacterBody3D, at: Vector3, size: Vector3) -> int:
	var shape := BoxShape3D.new()
	shape.size = size
	return mount(body, at, shape)


static func mount(body: CharacterBody3D, at: Vector3, shape: Shape3D) -> int:
	var id := body.create_shape_owner(body)
	body.shape_owner_add_shape(id, shape)
	body.shape_owner_set_transform(id, Transform3D(Basis.IDENTITY, at))
	return id
