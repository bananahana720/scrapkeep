extends RefCounted
# Where a ball that left a fight is set back, and which way it rolls on. The physics says where there is room now. What it
# cannot see, such as a part that turns solid later or a mark that is about to burn, the boss answers through `allowed`.
# Every search goes in one fixed order, so the same state gives the same place.

const Tuning := preload("res://src/movement/tuning.gd")
const Hazard := preload("res://src/boss/hazard.gd")

# What stops a ball: the ground with all that stands on it, and the bodies of machines.
const SOLID := 1 | 4
const BERTH := Tuning.RADIUS + 0.25
# The search starts this far above the wanted place and wants a floor within DROP_M below that.
const ABOVE_M := 0.5
const DROP_M := 4.0
# A place found elsewhere is this far above where the ball would lie.
const LIFT_M := 0.75
# Round the ring in steps this long, then on rings nearer or farther by these.
const ROUND_M := 2.0
const RINGS: Array[float] = [0.0, -3.0, 3.0, -6.0, -9.0, -12.0, -15.0]
const NEAREST_M := 6.0
# The way that must be open, walked in steps: up at most UP_M a step, down at most DOWN_M.
const RUN_M := 10.0
const STEP_M := 0.5
const UP_M := 0.3
const DOWN_M := 0.6
const TURNS := 12
# As good as along the ring, not out of it.
const ALONG := -0.05
# This far from the edge of a mark.
const MARK_M := 1.5


# The free place nearest to `wish` on the ring round `centre`: room for the ball, a floor below, an open way inwards, and
# `allowed(floor point)`. Where none is left, the open one farthest from `machine`, then any with room and a floor.
static func place(space: PhysicsDirectSpaceState3D, wish: Vector3, centre: Vector3, allowed: Callable, machine: Vector3) -> Vector3:
	var query := _ball()
	var out := (wish - centre).slide(Vector3.UP)
	var ring := out.length()
	out = out / ring if ring > 0.01 else Vector3.BACK
	var refused: Array[Vector3] = []
	var shut: Array[Vector3] = []
	for shift in RINGS:
		var r := ring + shift
		if r < NEAREST_M and shift != 0.0:
			continue
		for i in maxi(1, ceili(TAU * r / ROUND_M)):
			var turn := ceilf(i * 0.5) * (1.0 if i % 2 == 0 else -1.0) * ROUND_M / maxf(r, ROUND_M)
			var at := centre + out.rotated(Vector3.UP, turn) * r
			at.y = wish.y
			var lies := _lies(space, query, at)
			if not lies.is_finite():
				continue
			if not allowed.call(lies + Vector3.DOWN * BERTH):
				refused.append(lies)
			elif not _open(space, query, lies, centre):
				shut.append(lies)
			else:
				return wish if shift == 0.0 and i == 0 else lies + Vector3.UP * LIFT_M
	var farthest := func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(machine) > b.distance_squared_to(machine)
	refused.sort_custom(farthest)
	for lies in refused:
		if _open(space, query, lies, centre):
			return lies + Vector3.UP * LIFT_M
	refused.append_array(shut)
	refused.sort_custom(farthest)
	return refused[0] + Vector3.UP * LIFT_M if not refused.is_empty() else wish


# The level part of `rolling` with all its speed, turned towards `centre` only as far as it takes to stay in and off the walls.
static func way(space: PhysicsDirectSpaceState3D, at: Vector3, rolling: Vector3, centre: Vector3) -> Vector3:
	var level := rolling.slide(Vector3.UP)
	var inward := (centre - at).slide(Vector3.UP).normalized()
	if level.is_zero_approx() or inward.is_zero_approx():
		return level
	var query := _ball()
	var lies := _lies(space, query, at)
	var off := level.signed_angle_to(inward, Vector3.UP)
	for i in TURNS:
		var turned := level.rotated(Vector3.UP, off * i / TURNS)
		if turned.normalized().dot(inward) >= ALONG and lies.is_finite() and _open(space, query, lies, lies + turned.normalized() * RUN_M):
			return turned
	return inward * level.length()


# Whether no mark lies on this point of the floor or right beside it, nor is about to.
static func clear_of(marks: Array, at: Vector3) -> bool:
	for beside: Vector3 in [Vector3.ZERO, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		if marks.any(func(mark: Hazard) -> bool: return mark.will_burn(at + beside * MARK_M)):
			return false
	return true


static func _ball() -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = BERTH
	query.shape = shape
	query.collision_mask = SOLID
	return query


# Where a ball let go just above `at` comes to lie, or INF without room or floor.
static func _lies(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, at: Vector3) -> Vector3:
	var from := at + Vector3.UP * ABOVE_M
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = Vector3.ZERO
	if not space.intersect_shape(query, 1).is_empty():
		return Vector3.INF
	# Under its middle too, or it hangs on an edge.
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * (DROP_M + BERTH), SOLID)).is_empty():
		return Vector3.INF
	return _moved(space, query, from, Vector3.DOWN * DROP_M, true)


# Whether a ball that lies at `from` can roll RUN_M towards `to`: no wall, no step, no hole.
static func _open(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, from: Vector3, to: Vector3) -> bool:
	var ahead := (to - from).slide(Vector3.UP)
	var step := ahead.normalized() * STEP_M
	var at := from
	for i in floori(minf(ahead.length(), RUN_M) / STEP_M + 0.01):
		at = _moved(space, query, at, Vector3.UP * UP_M, false)
		if at.is_finite():
			at = _moved(space, query, at, step, false)
		if at.is_finite():
			at = _moved(space, query, at, Vector3.DOWN * (UP_M + DOWN_M), true)
		if not at.is_finite():
			return false
	return true


# The end of one straight move. INF if it meets something it should not, or meets nothing where it should.
static func _moved(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, from: Vector3, motion: Vector3, meets: bool) -> Vector3:
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = motion
	var share := space.cast_motion(query)
	if (share[1] < 1.0) != meets:
		return Vector3.INF
	return from + motion * (share[0] if meets else 1.0)
