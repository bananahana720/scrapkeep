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
## The drawn stone: how fine its surface is, how large a chip is, and how far it may lie behind and before the solid.
const AROUND := 96
const ROW_M := 0.15
const CHIP_M2 := 1.3
## A flat face in a round wall stands out this much in its middle. Two faces meet over this distance.
const FLAT_M := 0.05
const MEET_M := 0.8
const SINKS_M := 0.3
const STANDS_OUT_M := 0.1
## Broken joints in it, metres below the edge of the drum, and their depth.
const JOINTS := [1.05, 0.45]
const JOINT_M := 0.14
## Fallen pieces round it, and how far from the drum they reach.
const FALLEN := Vector2i(24, 36)
const PIECES_M := 0.35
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
# its shader shows as plain stone. No two are alike: chips, broken joints, a worn edge and fallen pieces follow from where the
# post stands. The stone lies at most SINKS_M behind the solid and STANDS_OUT_M before it.
static func drawn(mesh: Mesh, foot: Dictionary, draw: Transform3D, bare: Color) -> ArrayMesh:
	var out := mesh.duplicate() as ArrayMesh
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var into: Transform3D = draw.affine_inverse() * (foot.at as Transform3D)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i((foot.post as Vector3).round()))
	var chips := _chips(foot, rng)
	var rows := PackedVector3Array()		# out, up, and the way the row faces: 0 out, 1 up
	var y := -float(foot.deep)
	while y < foot.wall - ROW_M * 0.5:
		rows.append(Vector3(foot.radius, y, 0.0))
		y += ROW_M if y >= -ROW_M else -y
	var top := _top(foot)
	var climbs := ceili((foot.radius - top.x) / ROW_M)
	for k in climbs + 1:
		rows.append(Vector3(lerpf(foot.radius, top.x, float(k) / climbs), lerpf(foot.wall, top.y, float(k) / climbs), 0.5))
	var grid: Array[PackedVector3Array] = []
	for row in rows:
		var ring := PackedVector3Array()
		for i in AROUND:
			ring.append(_worn(foot, chips, row, TAU * i / AROUND))
		grid.append(ring)
	for n in grid.size() - 1:
		for i in AROUND:
			var next := (i + 1) % AROUND
			_face(tool, into, bare, [grid[n][i], grid[n + 1][next], grid[n + 1][i]])
			_face(tool, into, bare, [grid[n][i], grid[n][next], grid[n + 1][next]])
	for i in rng.randi_range(FALLEN.x, FALLEN.y):
		_piece(tool, into, bare, foot, rng)
	tool.generate_normals()
	tool.generate_tangents()
	return tool.commit(out)


# The broken faces of the stone: where each has its middle (round the foot and up, in metres), how far it stands out, and how it leans.
static func _chips(foot: Dictionary, rng: RandomNumberGenerator) -> Array[Dictionary]:
	var chips: Array[Dictionary] = []
	var round_m: float = TAU * foot.radius
	var high: float = foot.wall + (foot.radius - _top(foot).x) * 1.5
	for i in ceili(round_m * high / CHIP_M2):
		chips.append({"at": Vector2(rng.randf() * round_m, rng.randf() * high), "out": rng.randf_range(-0.8 * SINKS_M, STANDS_OUT_M),
			"lean": Vector2(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.12, 0.04)), "wide": rng.randf_range(0.35, 0.6)})
	return chips


# A point of the worn stone. The nearest chip says how far it stands out: a flat face, taller than it is wide, as the rock of
# the post breaks. Where two meet, one slopes to the other. Joints run round it and come and go.
static func _worn(foot: Dictionary, chips: Array[Dictionary], row: Vector3, angle: float) -> Vector3:
	var round_m: float = TAU * foot.radius
	var here := Vector2(angle * foot.radius, row.y if row.z == 0.0 else foot.wall + (foot.radius - row.x) * 1.41)
	var near := Vector2(INF, INF)
	var off := Vector2.ZERO		# of the nearest chip and the next one
	for chip in chips:
		var way := Vector2(wrapf(here.x - chip.at.x, -round_m * 0.5, round_m * 0.5), here.y - chip.at.y)
		var far := Vector2(way.x / chip.wide, way.y).length()
		if far >= near.y:
			continue
		var out: float = chip.out + way.dot(chip.lean) + FLAT_M - way.x * way.x * 0.5 / foot.radius
		if far < near.x:
			near = Vector2(far, near.x)
			off = Vector2(out, off.x)
		else:
			near.y = far
			off.y = out
	var stands := lerpf((off.x + off.y) * 0.5, off.x, clampf((near.y - near.x) / MEET_M, 0.0, 1.0))
	var bend: float = foot.post.x + foot.post.z
	for joint: float in JOINTS:
		var at: float = foot.wall - joint + 0.2 * sin(angle * 2.0 + bend + joint * 7.0) + 0.09 * sin(angle * 5.0 + bend * 1.7)
		if row.z == 0.0 and sin(angle * 3.0 + bend + joint * 11.0) > 0.1:
			stands -= JOINT_M * maxf(0.0, 1.0 - absf(row.y - at) / ROW_M)
	# The edge of the drum is worn away most.
	stands -= 0.14 * maxf(0.0, 1.0 - absf(here.y - foot.wall) / 0.35)
	stands = clampf(stands, -SINKS_M, STANDS_OUT_M)
	var faces := Vector2(1.0, 0.0) if row.z == 0.0 else Vector2.ONE.normalized()
	var way_out := Vector2.from_angle(angle)
	return Vector3(way_out.x * (row.x + stands * faces.x), row.y + stands * faces.y, way_out.y * (row.x + stands * faces.x))


# A piece that broke off: on the ground against the drum, or on the shoulder. Low enough that a ball which rolls through it
# is as near to the solid as the rest of the stone is.
static func _piece(tool: SurfaceTool, into: Transform3D, bare: Color, foot: Dictionary, rng: RandomNumberGenerator) -> void:
	var size := rng.randf_range(0.14, 0.34)
	var angle := rng.randf() * TAU
	var on_top := rng.randf() < 0.3
	var far: float = foot.radius + rng.randf_range(-0.05, PIECES_M - size) if not on_top else foot.radius - rng.randf_range(0.25, foot.radius * 0.35)
	var up: float = 0.05 if not on_top else foot.wall + (foot.radius - far) * SHOULDER_SLOPE
	var middle := Vector3(cos(angle) * far, up, sin(angle) * far)
	var turn := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
	var corners := PackedVector3Array()
	for i in 8:
		var corner := Vector3(1.0 if i & 1 else -1.0, 0.7 if i & 2 else -0.7, 0.85 if i & 4 else -0.85)
		corners.append(middle + turn * (corner * size * rng.randf_range(0.55, 0.85)))
	for side: Array in [[0, 1, 3, 2], [5, 4, 6, 7], [4, 0, 2, 6], [1, 5, 7, 3], [2, 3, 7, 6], [4, 5, 1, 0]]:
		_face(tool, into, bare, [corners[side[0]], corners[side[2]], corners[side[1]]])
		_face(tool, into, bare, [corners[side[0]], corners[side[3]], corners[side[2]]])


# One flat face. The stone's picture lies on it from the side it faces most.
static func _face(tool: SurfaceTool, into: Transform3D, bare: Color, points: Array) -> void:
	var out: Vector3 = (points[2] - points[0]).cross(points[1] - points[0]).normalized().abs()
	for p: Vector3 in points:
		var uv := Vector2(p.x, p.z)
		if out.y < maxf(out.x, out.z):
			uv = Vector2(p.z, p.y) if out.x > out.z else Vector2(p.x, p.y)
		tool.set_color(bare)
		tool.set_uv(uv)
		tool.add_vertex(into * p)
