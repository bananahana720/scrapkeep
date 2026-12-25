extends RefCounted
# The round foot of a lone stone post: a drum of the same stone that leans with the ground it stands on, wide enough to hold
# every knob of the rock that a rolling ball could catch. A ball that brushes it slides on along it.
# The drum and its sloping shoulder are solid as they are drawn.

## How high the drum stands over the ground. A rolling ball meets it at 1 m.
const WALL_M := 1.7
## The shoulder slopes up from the edge of the drum to the rock, so that nothing comes to rest on it.
const SHOULDER_SLOPE := 1.0
const SHOULDER_IN := 0.5
## How deep the drum goes into the ground, below the lowest ground round it.
const DEEP_M := 0.6
const FALL_MAX_M := 4.0
## The most a side of the drum faces up. From 0.45 the ball takes a face for ground and turns its spin to it.
const LEAN_MAX := 0.35
const SPARE_M := 0.05
const SAMPLE_M := 4.0
const SAMPLES := 16
const ROUND := 64
## Worn joints round the drum, metres below its edge, and their depth.
const JOINTS := [1.05, 0.45]
const JOINT_M := 0.09
const BALL_M := 1.0
const LEVEL_M := 0.1
## No rock higher than this over the middle of the foot meets a rolling ball, on the steepest ground a post stands on.
const REACH_M := 6.0


# The foot round `faces`, the triangles of one post as drawn, with the post at `origin` on `ground` (all in world space).
# post: the origin. at: the middle of the foot on the ground, its y axis square to the ground. radius, wall and deep are metres from there.
static func fit(faces: PackedVector3Array, origin: Vector3, ground: Callable) -> Dictionary:
	var heights := PackedFloat32Array()
	var slope := Vector2.ZERO
	for i in SAMPLES:
		var way := Vector2.from_angle(TAU * i / SAMPLES)
		var h := (float(ground.call(origin.x + way.x * SAMPLE_M, origin.z + way.y * SAMPLE_M)) if ground.is_valid() else origin.y) - origin.y
		heights.append(h)
		slope += way * h * 2.0 / (SAMPLES * SAMPLE_M)
	slope = slope.limit_length(tan(asin(LEAN_MAX)))
	var up := Vector3(-slope.x, 1.0, -slope.y).normalized()
	var side := up.cross(Vector3.BACK).normalized()
	var at := Transform3D(Basis(side, up, side.cross(up)), origin)
	var over := 0.0
	var under := 0.0
	var inv := at.affine_inverse()
	for i in SAMPLES:
		var way := Vector2.from_angle(TAU * i / SAMPLES) * SAMPLE_M
		var off := (inv * (origin + Vector3(way.x, heights[i], way.y))).y
		over = maxf(over, off)
		under = minf(under, off)
	over = minf(over, BALL_M)
	var wall := WALL_M + over
	var ball := BALL_M + over
	var levels := PackedFloat32Array([0.0])
	for k in ceili((ball + BALL_M - wall) / LEVEL_M) + 1:
		levels.append(minf(wall + k * LEVEL_M, ball + BALL_M))
	var bands: Array[PackedVector2Array] = []		# the rock at the height of the ball, by level
	bands.resize(levels.size() - 1)
	for i in range(0, faces.size(), 3):
		if minf(faces[i].y, minf(faces[i + 1].y, faces[i + 2].y)) > origin.y + REACH_M:
			continue
		var corners := [inv * faces[i], inv * faces[i + 1], inv * faces[i + 2]]
		for e in 3:
			_cut(corners[e], corners[(e + 1) % 3], levels, bands)
	var knobs := PackedVector3Array()		# x and y on the ground, z how far the rock may stand out there before the ball meets it
	for k in bands.size():
		for p in Geometry2D.convex_hull(bands[k]):
			knobs.append(Vector3(p.x, p.y, 0.0 if k == 0 else BALL_M - sqrt(maxf(0.0, BALL_M * BALL_M - (levels[k] - ball) * (levels[k] - ball)))))
	var middle := Vector2.ZERO
	var radius := 0.0
	for turn in 60:
		var far := Vector2.ZERO
		radius = 0.0
		for k in knobs:
			var reach := middle.distance_to(Vector2(k.x, k.y)) - k.z
			if reach > radius:
				radius = reach
				far = Vector2(k.x, k.y)
		if turn < 59:
			middle += (far - middle) / (turn + 2.0)
	at.origin = at * Vector3(middle.x, 0.0, middle.y)
	return {"post": origin, "at": at, "radius": radius + SPARE_M, "wall": wall, "deep": minf(-under, FALL_MAX_M) + DEEP_M}


# Puts the ends of the edge from a to b, and where it crosses a level, into the band below.
static func _cut(a: Vector3, b: Vector3, levels: PackedFloat32Array, bands: Array[PackedVector2Array]) -> void:
	if maxf(a.y, b.y) < 0.0 or minf(a.y, b.y) > levels[-1]:
		return
	for k in bands.size():
		for p: Vector3 in [a, b]:
			if p.y >= levels[k] and p.y <= levels[k + 1]:
				bands[k].append(Vector2(p.x, p.z))
		for y in [levels[k], levels[k + 1]]:
			if (a.y - y) * (b.y - y) < 0.0:
				var p := a.lerp(b, (y - a.y) / (b.y - a.y))
				bands[k].append(Vector2(p.x, p.z))


# [shape, where] of the solids of a post, in world space: the drum, its shoulder, and the rock as it is drawn.
static func solids(foot: Dictionary, faces: PackedVector3Array) -> Array:
	var drum := CylinderShape3D.new()
	drum.radius = foot.radius
	drum.height = foot.wall + foot.deep
	var shoulder := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for ring: Vector2 in [Vector2(foot.radius, foot.wall), _top(foot)]:
		for i in ROUND / 2:
			var way := Vector2.from_angle(TAU * i * 2.0 / ROUND) * ring.x
			points.append(foot.at * Vector3(way.x, ring.y, way.y) - foot.post)
	shoulder.points = points
	var post := Transform3D(Basis.IDENTITY, foot.post)
	var rock := ConcavePolygonShape3D.new()
	rock.set_faces(Transform3D(Basis.IDENTITY, -foot.post) * faces)
	return [[drum, foot.at * Transform3D(Basis.IDENTITY, Vector3.UP * (foot.wall - foot.deep) * 0.5)], [shoulder, post], [rock, post]]


# The upper edge of the shoulder: how far out, how high.
static func _top(foot: Dictionary) -> Vector2:
	return Vector2(foot.radius * SHOULDER_IN, foot.wall + foot.radius * (1.0 - SHOULDER_IN) * SHOULDER_SLOPE)


# `mesh` with the foot as one more surface. `draw` is the world transform the post is drawn with, `bare` the vertex colour that
# its shader shows as plain stone.
static func drawn(mesh: Mesh, foot: Dictionary, draw: Transform3D, bare: Color) -> ArrayMesh:
	var out := mesh.duplicate() as ArrayMesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var into: Transform3D = draw.affine_inverse() * (foot.at as Transform3D)
	var normals := into.basis.inverse().transposed()
	var rings := [Vector2(foot.radius, -foot.deep)]
	for joint: float in JOINTS:
		for step: Vector2 in [Vector2(0.0, -JOINT_M), Vector2(JOINT_M, 0.0), Vector2(0.0, JOINT_M)]:
			rings.append(Vector2(foot.radius - step.x, foot.wall - joint + step.y))
	rings.append_array([Vector2(foot.radius, foot.wall - JOINT_M), Vector2(foot.radius - JOINT_M, foot.wall), _top(foot), Vector2(0.0, _top(foot).y)])
	for n in rings.size() - 1:
		var out_up: Vector2 = (rings[n + 1] - rings[n]).orthogonal().normalized()		# the way the band faces: out, up
		if out_up.x < 0.0 or (out_up.x == 0.0 and out_up.y < 0.0):
			out_up = -out_up
		var band := [rings[n], rings[n + 1], out_up]
		for i in ROUND:
			for corner: Array in [[i, 0], [i + 1, 1], [i, 1], [i, 0], [i + 1, 0], [i + 1, 1]]:
				var way := Vector2.from_angle(TAU * corner[0] / ROUND)
				var ring: Vector2 = band[corner[1]]
				tool.set_color(bare)
				tool.set_uv(Vector2(ring.x * TAU * corner[0] / ROUND, ring.y))
				tool.set_normal((normals * Vector3(way.x * band[2].x, band[2].y, way.y * band[2].x)).normalized())
				tool.add_vertex(into * Vector3(way.x * ring.x, ring.y, way.y * ring.x))
	tool.index()
	tool.generate_tangents()
	return tool.commit(out)
