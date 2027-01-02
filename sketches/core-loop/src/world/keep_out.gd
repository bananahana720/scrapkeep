extends Node
# Round places packs stay out of. They come as far as the edge, wait there, and shoot in from there if they can shoot.
# Whoever is in one walks out: walls hold them like anybody else. A Warden, a boss and their pieces go where they like.
# The player cannot sit in one for good: after OPENS_S in it the packs come in after them, and stay free to until the player
# has been out of it for as long. A machine runs straight at the ball, so at the wall of an open place it would stand for good:
# there it is led round to the door and in. Only GUESTS are in at once, one at a time along a jamb, and the others wait beside
# the door, so that the ball has a way out past them. What ambles about its post is not led, it is kept out of the lane
# before the door while the ball is inside. What digs never comes up in one, open or not (pit_jaw.gd _kept_off).
#
# Rows: "id", "at" Vector2 in map metres, "radius_m", "y" [lowest, highest] in metres, which floor it is on.

const SiltBoil := preload("res://src/combat/silt_boil.gd")
const PitJaw := preload("res://src/combat/pit_jaw.gd")
const Roster := preload("res://src/combat/roster.gd")

const OUT_MPS := 20.0
const OPENS_S := 12.0
# Along a wall a machine finds its way out in this many bends.
const BENDS := 2
# Who comes this near the wall of an open place is led, round it at ROUND_M from it, in bites of BITE_RAD, no slower than a
# pack runs. IN_M behind the wall a machine finds the ball by itself.
const LED_M := 7.0
const ROUND_M := 3.0
const BITE_RAD := PI / 6.0
const IN_M := 3.0
# A guest no farther behind the wall than this stands in the door. The next one waits until it has gone on, and it is led on
# unless the ball is there too.
const BY_DOOR_M := 5.0
const LED_MPS := 10.0
# So far before the wall goes the lane that what ambles is kept out of, and at this pace it steps aside.
const LANE_OUT_M := 9.0
const FAR_M := 40.0
# It leaves so much room beside the lane that a machine on its way to where it waits gets past it.
const PAST_M := 3.0
const ASIDE_MPS := 3.0
const SILL_M := 0.3
# Nobody counts as wider to each side: a drill's long arm would send it so far off that it could not reach the ball.
const WIDE_MOST_M := 3.4
const GUESTS := 2
# A machine's middle goes in this far from the jamb. This much nearer to it a machine would catch on it and goes back out to
# the mouth of its lane first, this much further off it is in its lane still.
const JAMB_M := 1.3
const CATCHES_M := 0.2
const LANE_M := 1.2
# The others stand at the wall, the first on each side so far from the middle of the door, the next so much further.
const WAIT_RAD := PI * 2.0 / 9.0
const NEXT_RAD := PI / 15.0
const AT_WALL_M := 1.2
const OFF_WALL_M := 0.6
# Whoever is no guest is stopped this far before the wall, more than a lunge goes in one step: a wait turns into a lunge at the ball.
const STOPS_M := 0.6
# Behind the back, this far round from the door, all go round on the side of the first, so that they don't meet head on.
const BACK_RAD := PI * 2.0 / 3.0

var rows: Array = []
var ball: Variant
# Gives the door of what stands at a place in the map: "way" Vector2 out of it, "wall_m" from the middle, "half_m" wide. {} for none.
var door := Callable()
var most_in := GUESTS
# By id: how long the player has been in, and which are open to the packs.
var _stayed := {}
var _open := {}
# By id: the machines that may go in.
var _guests := {}


func setup(places: Array, ball_ref: Variant, door_at := Callable()) -> void:
	rows = places
	ball = ball_ref
	door = door_at


func _enter_tree() -> void:
	add_to_group(PitJaw.KEEPS_OFF)


# Whether that is in one of the places here, open or not.
func holds(at: Vector3) -> bool:
	return rows.any(func(row: Dictionary) -> bool: return inside(row, at) > 0.0)


func open(id: String) -> bool:
	return _open.has(id)


func _physics_process(delta: float) -> void:
	for row: Dictionary in rows:
		_watch(row, delta)
	for unit: Node3D in get_tree().get_nodes_in_group("enemy"):
		for row: Dictionary in rows:
			if not open(row.id) and inside(row, unit.global_position) > 0.0 and not SiltBoil.set_piece(unit):
				_walk_out(unit, row, inside(row, unit.global_position), delta)
	if door.is_valid():
		for row: Dictionary in rows:
			_lead(row, delta)


# How far in from the edge a place is, 0 or less outside.
static func inside(row: Dictionary, at: Vector3) -> float:
	return row.radius_m - Vector2(at.x, at.z).distance_to(row.at) if at.y > row.y[0] and at.y < row.y[1] else 0.0  # gone-name-ok


func _ball_at() -> Vector3:
	var body: Object = ball
	return body.call("ball_position")


func _watch(row: Dictionary, delta: float) -> void:
	var stayed: float = clampf(_stayed.get(row.id, 0.0) + (delta if inside(row, _ball_at()) > 0.0 else -delta), 0.0, OPENS_S)
	_stayed[row.id] = stayed
	if stayed >= OPENS_S:
		_open[row.id] = true
	elif stayed <= 0.0:
		var _was := _open.erase(row.id)


# Out by `far` metres, and against its own run in on top: a lunge is faster than OUT_MPS.
func _walk_out(unit: Node3D, row: Dictionary, far: float, delta: float) -> void:
	var off := _off(unit, row)
	_step_out(unit, off.normalized() if off.length() > 0.01 else Vector2.DOWN, far, OUT_MPS, delta)


static func _step_out(unit: Node3D, way: Vector2, far: float, mps: float, delta: float) -> void:
	var runs: Vector3 = unit.get("velocity") if unit is CharacterBody3D else Vector3.ZERO
	var out := way * minf(far, (mps + maxf(0.0, -Vector2(runs.x, runs.z).dot(way))) * delta)
	var step := Vector3(out.x, 0.0, out.y)
	for i in BENDS:
		var wall: KinematicCollision3D = unit.call("move_and_collide", step)
		if wall == null:
			return
		step = wall.get_remainder().slide(wall.get_normal())


# Everybody at the wall of a place the ball is in: beside its door, or in once it is open.
func _lead(row: Dictionary, delta: float) -> void:
	var at := _ball_at()
	var to: Dictionary = door.call(row.at) if inside(row, at) > 0.0 else {}
	if to.is_empty() or Vector2(at.x, at.z).distance_to(row.at) >= to.wall_m:
		return
	for unit: Node3D in get_tree().get_nodes_in_group("enemy"):
		if unit.global_position.y > row.y[0] and unit.global_position.y < row.y[1]:
			_clear_lane(unit, _off(unit, row), to, delta)
	var there := get_tree().get_nodes_in_group("enemy").filter(func(unit: Node3D) -> bool:
		return unit.global_position.y > row.y[0] and unit.global_position.y < row.y[1] and _walks(unit) and _off(unit, row).length() <= to.wall_m + LED_M)
	var left := {}
	for i in there.size():
		# The one that was there first goes first if two have as far to go.
		left[there[i]] = way_left(_off(there[i], row), to) + i * 0.001
	there.sort_custom(func(a: Node3D, b: Node3D) -> bool: return left[a] < left[b])
	var last: Array = _guests.get(row.id, [])
	var guests: Array = last.filter(func(unit: Variant) -> bool: return is_instance_valid(unit) and left.has(unit))
	for unit: Node3D in there:
		if open(row.id) and guests.size() < most_in and not guests.has(unit):
			guests.append(unit)
	_guests[row.id] = guests
	var door_free := true
	var waiting := [0, 0]
	var stands_m: float = AT_WALL_M if open(row.id) else row.radius_m - to.wall_m + 0.2  # gone-name-ok
	var way: Vector2 = to.way
	for unit: Node3D in there:
		var off := _off(unit, row)
		var side := side_of(off if absf(way.angle_to(off)) < BACK_RAD else _off(there[0], row), to)
		if guests.has(unit) and is_in(off, to):
			if off.dot(way) > to.wall_m - BY_DOOR_M:
				door_free = false
				if (Vector2(at.x, at.z) - Vector2(row.at)).dot(way) < to.wall_m - BY_DOOR_M:
					_send(unit, row, way * (to.wall_m - BY_DOOR_M - 1.0) + way.rotated(side * PI * 0.5) * (to.half_m - JAMB_M))
			continue
		if guests.has(unit) and door_free:
			door_free = false
			_send(unit, row, way_in(off, to, side))
		elif off.length() < to.wall_m + (0.0 if guests.has(unit) else STOPS_M):
			_walk_out(unit, row, to.wall_m + STOPS_M - off.length(), delta)
		else:
			var n: int = waiting[int(side > 0.0)]
			waiting[int(side > 0.0)] = n + 1
			# Not so near that it runs into the wall: it would look for a way along it, across the door.
			_send(unit, row, _round(off, way.rotated(side * (WAIT_RAD + n * NEXT_RAD)), side, to, maxf(stands_m, _radius(unit) + OFF_WALL_M)))


# To the nearer side of the lane, and off the sill on the way.
func _clear_lane(unit: Node3D, off: Vector2, to: Dictionary, delta: float) -> void:
	var way: Vector2 = to.way
	# Most are nowhere near, and that is the cheapest to see.
	if off.length_squared() > FAR_M * FAR_M or off.dot(way) < to.wall_m - IN_M or not _ambles(unit):
		return
	var wide := _wide(unit)
	var across := way.rotated(side_of(off, to) * PI * 0.5)
	var out := off.dot(way)
	var in_it: float = to.half_m + PAST_M + wide - off.dot(across)
	if out > to.wall_m + LANE_OUT_M + wide or in_it <= 0.0:
		return
	var sill: float = to.wall_m + wide - out
	# Straight out of the door, or it would wedge on the frame. One that keeps coming back onto the sill still goes aside.
	if sill > 0.0:
		_step_out(unit, way, sill, ASIDE_MPS, delta)
	if sill < SILL_M:
		_step_out(unit, across, in_it, ASIDE_MPS, delta)


# Half as wide as what of it can touch a door. A slab or a jaw stands out far beyond its "radius".
static func _wide(unit: Node3D) -> float:
	var out := _radius(unit)
	if unit is CollisionObject3D:
		var body := (unit as CollisionObject3D).get_rid()
		for i in PhysicsServer3D.body_get_shape_count(body):
			var shape := PhysicsServer3D.body_get_shape(body, i)
			if PhysicsServer3D.shape_get_type(shape) == PhysicsServer3D.SHAPE_BOX:
				var half: Vector3 = PhysicsServer3D.shape_get_data(shape)
				var at := PhysicsServer3D.body_get_shape_transform(body, i).origin
				out = maxf(out, maxf(half.x + absf(at.x), half.z + absf(at.z)) * unit.scale.x)
	return minf(out, WIDE_MOST_M)


static func _radius(unit: Node3D) -> float:
	var radius: Variant = unit.get("radius")
	return float(radius) if radius != null else 1.0


func _send(unit: Node3D, row: Dictionary, next: Vector2) -> void:
	var spot: Vector2 = row.at + next
	var far := spot.distance_to(Vector2(unit.global_position.x, unit.global_position.z))
	unit.call("rally_to", Vector3(spot.x, unit.global_position.y, spot.y), maxf(far, 0.1) / LED_MPS)


static func _off(unit: Node3D, row: Dictionary) -> Vector2:
	return Vector2(unit.global_position.x, unit.global_position.z) - row.at


static func _walks(unit: Node3D) -> bool:
	return unit.has_method("rally_to") and not SiltBoil.set_piece(unit) \
		and _chassis(unit).get("move_class", "") == "ground"


# On the ground without being a walker. Not while it winds up: it strikes from where it stands.
static func _ambles(unit: Node3D) -> bool:
	return unit.has_method("can_rally") and not SiltBoil.set_piece(unit) \
		and _chassis(unit).get("move_class", "") == "fixed" and bool(unit.call("can_rally"))


static func _chassis(unit: Node3D) -> Dictionary:
	return Roster.CHASSIS.get(str(unit.get("kind")), {})


# On which side of the door a machine is, as the sign of the turn from the door to it.
static func side_of(off: Vector2, to: Dictionary) -> float:
	var way: Vector2 = to.way
	return 1.0 if way.angle_to(off) >= 0.0 else -1.0


static func is_in(off: Vector2, to: Dictionary) -> bool:
	var way: Vector2 = to.way
	return off.length() < to.wall_m and off.dot(way) < to.wall_m - IN_M


# How far a machine has to go to be in, about: to the door along the wall, then through it.
static func way_left(off: Vector2, to: Dictionary) -> float:
	var way: Vector2 = to.way
	return 0.0 if is_in(off, to) else absf(way.angle_to(off)) * (to.wall_m + ROUND_M) + maxf(0.0, off.length() - to.wall_m + IN_M)


# Where a machine goes next to get in along the jamb on `side`, as `off` from the middle too.
static func way_in(off: Vector2, to: Dictionary, side: float) -> Vector2:
	var way: Vector2 = to.way
	var wall_m: float = to.wall_m
	var across := way.rotated(side * PI * 0.5)
	var lane: float = to.half_m - JAMB_M
	var beside := off.dot(across) - lane
	if off.dot(way) > 0.0 and ((beside < CATCHES_M and beside > -LANE_M) or off.length() < wall_m):
		return way * (wall_m - IN_M - 1.0) + across * lane
	return _round(off, (way * (wall_m + ROUND_M) + across * lane).normalized(), side, to, ROUND_M)


# One bite along the wall towards `dir`, never across the back from one side to the other.
static func _round(off: Vector2, dir: Vector2, side: float, to: Dictionary, end_m: float) -> Vector2:
	var turn := off.angle_to(dir)
	if absf(turn) < BITE_RAD:
		return dir * (to.wall_m + end_m)
	var way: Vector2 = to.way
	var on := signf(turn) if absf(way.angle_to(off)) < BACK_RAD else -side
	return off.normalized().rotated(on * BITE_RAD) * (to.wall_m + ROUND_M)
