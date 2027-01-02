extends RefCounted
# How a body comes to rest after it has fallen flat. It does what a real one does: it stands on one corner, goes over
# that towards its middle until the next corner touches, then over the edge between the two, and so on, until its
# middle hangs over what it touches. Each turn is one look at its points, and two to five turns are enough.
# All of it is in the body's own space: x to its side, y up, z to its back, its own middle at zero. What turns is the
# way to the ground, `down`.

# How it starts: thrown on its back or its face, and if it can't stay there, over on one side as well.
const THROWN := deg_to_rad(92.0)
const ONTO_A_SIDE := deg_to_rad(75.0)
# It lies once its top is this far over and its own middle no higher than this. Else it only leans on what it carries.
const LIES_FROM := deg_to_rad(76.0)
const LIES_BELOW_M := 1.6
# Points this near the ground touch it. With its middle nearer than this to the edge of them the next push throws it over.
const TOUCH_M := 0.02
const SAFE_M := 0.05
const MOST_TURNS := 14


# roll and pitch: first the pitch about its side, then the roll about its length.
class Rest:
	var roll := 0.0
	var pitch := 0.0
	var high := 0.0
	var turns := 0
	var safe := false


# middle: where its weight is. top: the way its top pointed when it was struck. falls: -1 onto its back, 1 onto its face.
# weight: the way it is pulled, where up is away from the slope.
static func find(points: PackedVector3Array, middle: Vector3, top: Vector3, falls: float, weight := Vector3.DOWN) -> Rest:
	var best: Rest
	var lowest := INF
	var near_side := signf(middle.x) if middle.x != 0.0 else 1.0
	for roll: float in [0.0, near_side * ONTO_A_SIDE, -near_side * ONTO_A_SIDE]:
		var back := (Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, falls * THROWN)).inverse()
		var rest := _roll_over(points, middle, back * Vector3.DOWN, weight, falls)
		var lies := top.angle_to(Basis(Vector3.BACK, rest.roll) * Basis(Vector3.RIGHT, rest.pitch) * top) >= LIES_FROM
		if rest.safe and lies and rest.high <= LIES_BELOW_M:
			return rest
		var costs := rest.high + (0.0 if lies else 100.0) + (0.0 if rest.safe else 1000.0)
		if costs < lowest:
			lowest = costs
			best = rest
	return best


# The points it can come down on between here and there.
static func under(points: PackedVector3Array, rest: Rest) -> PackedVector3Array:
	var out := PackedVector3Array()
	for share: float in [0.4, 0.7]:
		var _full := out.append(_lowest(points, _down_at(rest, share)))
	var down := _down_at(rest, 1.0)
	var low := down.dot(_lowest(points, down)) - TOUCH_M
	for at in points:
		if down.dot(at) > low:
			var _more := out.append(at)
	return out


static func _down_at(rest: Rest, share: float) -> Vector3:
	return (Basis(Vector3.BACK, rest.roll * share) * Basis(Vector3.RIGHT, rest.pitch * share)).inverse() * Vector3.DOWN


static func _lowest(points: PackedVector3Array, down: Vector3) -> Vector3:
	var most := -INF
	var found := Vector3.ZERO
	for at in points:
		var reach := down.dot(at)
		if reach > most:
			most = reach
			found = at
	return found


static func _roll_over(points: PackedVector3Array, middle: Vector3, down: Vector3, weight: Vector3, falls: float) -> Rest:
	var pivot := _lowest(points, down)
	# Over a corner it turns any way, over an edge only to one of its two sides.
	var edge := Vector3.ZERO
	var rest := Rest.new()
	while rest.turns < MOST_TURNS:
		_turn_to(rest, down)
		var pull := _pull(rest, weight)
		var ground := down.dot(pivot)
		var hangs := middle + pull * ((ground - down.dot(middle)) / maxf(pull.dot(down), 0.1))
		var way := (hangs - pivot).slide(down)
		if edge != Vector3.ZERO:
			way = way.slide(edge.slide(down).normalized())
		if rest.turns >= 2:
			var side := _open_side(points, down, ground, hangs)
			if side.is_empty():
				rest.safe = true
				break
			pivot = side[0]
			way = side[1]
		if way.length_squared() < 0.000001:
			way = down.cross(Vector3.RIGHT) * falls if edge == Vector3.ZERO else edge.cross(down)
		way = way.normalized()
		ground = down.dot(pivot)
		# The point that takes the smallest turn to come down: of two angles the smaller has the smaller y for the same x.
		var from := way.dot(pivot)
		var ahead := 0.0
		var up := 0.0
		var next := pivot
		for at in points:
			var x := way.dot(at) - from
			var y := maxf(ground - down.dot(at), 0.0)
			if (next == pivot or y * ahead < up * x) and (x > 0.001 or y > TOUCH_M):
				ahead = x
				up = y
				next = at
		if next == pivot:
			break
		var turn := atan2(up, ahead)
		var over := (down * cos(turn) + way * sin(turn)).normalized()
		if rest.turns >= 2 and way.dot(hangs - pivot) < 0.0:
			# Its middle is not over this edge yet. A push takes it there, but it only goes on if it comes to lie lower. Else it comes back.
			_turn_to(rest, over)
			if _pull(rest, weight).dot(middle - pivot) <= pull.dot(middle - pivot):
				rest.safe = true
				break
		down = over
		edge = next - pivot
		rest.turns += 1
	rest.high = down.dot(pivot)
	_turn_to(rest, down)
	return rest


# The way it is pulled, seen from the body as it is turned now.
static func _pull(rest: Rest, weight: Vector3) -> Vector3:
	return (Basis(Vector3.BACK, rest.roll) * Basis(Vector3.RIGHT, rest.pitch)).inverse() * weight


# The roll and the pitch that bring this way to the ground.
static func _turn_to(rest: Rest, down: Vector3) -> void:
	rest.roll = asin(clampf(-down.x, -1.0, 1.0))
	rest.pitch = atan2(down.z, -down.y)
	# The same pose the other way round, for what lies on its side: less to turn until it is there.
	if absf(rest.pitch) + absf(rest.roll) > PI:
		rest.pitch -= signf(rest.pitch) * PI
		rest.roll = (PI if rest.roll >= 0.0 else -PI) - rest.roll


# Where it goes over next: a point on the edge of what touches the ground that its middle hangs over the most, and the way
# out over that edge. Nothing if it lies safely.
static func _open_side(points: PackedVector3Array, down: Vector3, ground: float, hangs: Vector3) -> PackedVector3Array:
	var x_way := down.cross(Vector3.RIGHT if absf(down.x) < 0.7 else Vector3.BACK).normalized()
	var y_way := down.cross(x_way)
	var on := PackedVector3Array()
	var flat := PackedVector2Array()
	for at in points:
		if down.dot(at) > ground - TOUCH_M:
			var _full := on.append(at)
			_full = flat.append(Vector2(x_way.dot(at), y_way.dot(at)))
	var ring := Geometry2D.convex_hull(flat)
	var middle := Vector2(x_way.dot(hangs), y_way.dot(hangs))
	var most := -SAFE_M
	var out := PackedVector3Array()
	for i in ring.size() - 1:
		var along := (ring[i + 1] - ring[i]).normalized()
		var over := -along.cross(middle - ring[i])
		if over > most:
			most = over
			out = PackedVector3Array([on[flat.find(ring[i])], x_way * along.y - y_way * along.x])
	return out
