extends RefCounted
# Where a ball that left a fight is set back, and which way it rolls on. The physics says where there is room now. What it
# cannot see, such as a part that turns solid later or a mark that is about to burn, the boss answers through `allowed`.
# Every search goes in one fixed order, so the same state gives the same place.

const Tuning := preload("res://src/movement/tuning.gd")
const Hazard := preload("res://src/boss/hazard.gd")

# What stops a ball: the ground with all that stands on it, and the bodies of machines.
const WORLD := 1
const SOLID := WORLD | 4
const BERTH := Tuning.RADIUS + 0.25
# The search starts this far above the wanted place and wants a floor within DROP_M below that.
const ABOVE_M := 0.5
const DROP_M := 4.0
# A place found elsewhere is this far above where the ball would lie.
const LIFT_M := 0.75
# The places that are tried, as [nearer to the middle by, how far round]: close together by the wanted one, then wider apart.
# They are few, and so are the ways walked from them, so that a fall where nothing is free costs no frame.
const SPOTS: Array[Array] = [
	[0.0, [0.0, 2.0, 4.0, 6.0, 8.0, 12.0, 18.0, 26.0, 36.0, 50.0, 70.0, 95.0, 125.0, 155.0]],
	[7.0, [0.0, 14.0, 32.0, 60.0, 100.0]],
	[14.0, [0.0, 14.0, 32.0, 60.0, 100.0]],
]
const WALKS := 8
const MORE_WALKS := 6
const LAST_WALKS := 3
const NEAREST_M := 6.0
# The way that must be open, walked in steps: up at most UP_M a step, down at most DOWN_M.
const RUN_M := 10.0
const STEP_M := 0.5
const UP_M := 0.3
const DOWN_M := 0.6
const TURNS := 12
const TURN := PI / 24.0
# As good as along the ring, not out of it.
const ALONG := -0.05
# This far from the edge of a mark.
const MARK_M := 1.5
# A ball that rolls on meets no mark for so far, or for RUN_M where that is not to be had. Looked at every LOOK_M.
const CLEAR_M := 20.0
const LOOK_M := 2.5


# The free place nearest to `wish` round `centre`: room for the ball, a floor below, `allowed(floor point)`, an open way inwards,
# and a way that is clear of `marks`: that one, or along the ring. The first WALKS places are walked from as they come, then
# MORE_WALKS spread over the rest. Where none of them will do, an open one without a clear way, then one that faces a wall,
# and only then one that is not allowed: the open one farthest from `machine`, or any.
static func place(space: PhysicsDirectSpaceState3D, wish: Vector3, centre: Vector3, allowed: Callable, machine: Vector3, marks: Array = []) -> Vector3:
	var query := _ball()
	var later: Array[Vector3] = []
	var hot: Array[Vector3] = []
	var shut: Array[Vector3] = []
	var refused: Array[Vector3] = []
	var walks := WALKS
	for at in _spots(wish, centre):
		var lies := _lies(space, query, at)
		if not lies.is_finite():
			continue
		if not allowed.call(lies + Vector3.DOWN * BERTH):
			refused.append(lies)
			continue
		var ways := _clear_ways(marks, lies, centre)
		if ways.is_empty():
			hot.append(lies)
		elif walks <= 0:
			later.append(lies)
		else:
			walks -= 1
			if _leads_on(space, query, lies, centre, ways):
				return wish if at == wish else lies + Vector3.UP * LIFT_M
			shut.append(lies)
	var more := mini(MORE_WALKS, later.size())
	for i in more:
		var lies := later[floori(float(i * later.size()) / more)]
		if _leads_on(space, query, lies, centre, _clear_ways(marks, lies, centre)):
			return lies + Vector3.UP * LIFT_M
	shut.append_array(later)
	var farthest := func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(machine) > b.distance_squared_to(machine)
	shut.sort_custom(farthest)
	refused.sort_custom(farthest)
	for lies: Vector3 in hot.slice(0, LAST_WALKS) + ([] if not shut.is_empty() else refused.slice(0, LAST_WALKS)):
		if _open(space, query, lies, centre):
			return lies + Vector3.UP * LIFT_M
	for left: Array[Vector3] in [shut, hot, refused]:
		if not left.is_empty():
			return left[0] + Vector3.UP * LIFT_M
	return wish


# The free place nearest to `wish` round a machine the ball must leave: room, a floor below, nothing of the world between `from`
# and it, and an open way off. Where none of them has such a way, the first with a floor. In the air, where no place has a
# floor, the first with room.
static func place_beside(space: PhysicsDirectSpaceState3D, from: Vector3, wish: Vector3, machine: CollisionObject3D, middle: Vector3) -> Vector3:
	var query := _ball()
	var floored := Vector3.INF
	var airy := Vector3.INF
	for at in _spots(wish, middle):
		var between := PhysicsRayQueryParameters3D.create(from, at, WORLD, [machine.get_rid()])
		if not space.intersect_ray(between).is_empty():
			continue
		var lies := _lies(space, query, at)
		if not lies.is_finite():
			query.transform = Transform3D(Basis.IDENTITY, at)
			query.motion = Vector3.ZERO
			if not airy.is_finite() and space.intersect_shape(query, 1).is_empty():
				airy = at
			continue
		var set_at := at if at == wish else lies + Vector3.UP * LIFT_M
		if _open(space, query, lies, lies + (lies - middle).slide(Vector3.UP).normalized() * RUN_M):
			return set_at
		if not floored.is_finite():
			floored = set_at
	if floored.is_finite():
		return floored
	return airy if airy.is_finite() else wish


# Whether the way in is open, and one of these ways is open too. ZERO among them stands for the way in.
static func _leads_on(space: PhysicsDirectSpaceState3D, query: PhysicsShapeQueryParameters3D, lies: Vector3, centre: Vector3, ways: Array[Vector3]) -> bool:
	return _open(space, query, lies, centre) \
			and ways.any(func(one: Vector3) -> bool: return one == Vector3.ZERO or _open(space, query, lies, lies + one * RUN_M))


# The ways from here that meet no mark: ZERO for straight in, which is enough, or else those along the ring.
static func _clear_ways(marks: Array, lies: Vector3, centre: Vector3) -> Array[Vector3]:
	var inward := (centre - lies).slide(Vector3.UP).normalized()
	if _clear(marks, lies, inward, RUN_M):
		return [Vector3.ZERO]
	var along := inward.cross(Vector3.UP)
	var ways: Array[Vector3] = [along, -along]
	return ways.filter(func(one: Vector3) -> bool: return _clear(marks, lies, one, RUN_M))


# The places to try, in their fixed order: round the ring from `wish` on, then round the rings nearer to the middle.
static func _spots(wish: Vector3, centre: Vector3) -> Array[Vector3]:
	var out := (wish - centre).slide(Vector3.UP)
	var ring := out.length()
	if ring < 0.01:
		return [wish]
	out /= ring
	var found: Array[Vector3] = []
	for row in SPOTS:
		var nearer: float = row[0]
		var r := ring - nearer
		if r < NEAREST_M and nearer > 0.0:
			continue
		for along: float in row[1]:
			if along > PI * r:
				break
			for side: float in [1.0, -1.0] if along > 0.0 else [1.0]:
				var at := centre + out.rotated(Vector3.UP, side * along / r) * r
				found.append(wish if along + nearer == 0.0 else Vector3(at.x, wish.y, at.z))
	return found


# The level part of `rolling` with all its speed, turned towards `centre` only as far as it takes to stay in, off the walls and
# out of `marks`, then past it, then the other way. Straight in, which place() found open, is what is left.
static func way(space: PhysicsDirectSpaceState3D, at: Vector3, rolling: Vector3, centre: Vector3, marks: Array = []) -> Vector3:
	var level := rolling.slide(Vector3.UP)
	var inward := (centre - at).slide(Vector3.UP).normalized()
	if level.is_zero_approx() or inward.is_zero_approx():
		return level
	var query := _ball()
	var lies := _lies(space, query, at)
	if not lies.is_finite():
		return inward * level.length()
	var turn := TURN if level.signed_angle_to(inward, Vector3.UP) >= 0.0 else -TURN
	var headings: Array[Vector3] = []
	for i: int in range(TURNS * 3 + 1) + range(-1, -TURNS - 1, -1):
		var turned := level.rotated(Vector3.UP, turn * i)
		if turned.normalized().dot(inward) >= ALONG:
			headings.append(turned)
	var shut: Array[Vector3] = []
	for clear_for: float in [CLEAR_M, RUN_M, 0.0]:
		for turned in headings:
			if turned in shut or not _clear(marks, lies, turned, clear_for):
				continue
			if _open(space, query, lies, lies + turned.normalized() * RUN_M):
				return turned
			shut.append(turned)
			if shut.size() >= TURNS:
				return inward * level.length()
	return inward * level.length()


# Whether a ball that rolls from here in this direction meets no mark for `far`, nor passes right beside one.
static func _clear(marks: Array, from: Vector3, heading: Vector3, far: float) -> bool:
	var ahead := heading.slide(Vector3.UP).normalized()
	var beside := ahead.cross(Vector3.UP) * MARK_M
	for mark: Hazard in marks:
		for i in floori(far / LOOK_M):
			var on := from + ahead * LOOK_M * (i + 1)
			for point: Vector3 in [on, on + beside, on - beside]:
				point.y = mark.ground_at(point) + BERTH
				if mark.will_burn(point):
					return false
	return true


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
