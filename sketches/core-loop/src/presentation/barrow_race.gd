extends RefCounted

# A wheelbarrow without an owner that takes the rolling ball for another barrow, and races it to a gate. Most of the
# way it stays level and teases. The last part it runs at its own honest pace, so a fast ball wins, but it never drops out
# of the picture. Beaten, it stops dead and what it carried flies on past the gate. If it wins, it does a lap of honour and falls over. It has no body: nothing here ever pushes,
# slows or steers the ball, and it keeps off the ball's line.

const BALL_M := 1.0
const WIDE_M := 0.9
const GRAVITY := 22.0

const SEE_M := 45.0
const START_MPS := 6.0
const START_M := Vector2(-16.0, 10.0)
const FAR_ASIDE_M := 16.0
# Out to the side of the ball, and how fast it changes over.
const BESIDE_M := 5.2
const LEAST_M := 3.9
# This far in front it may cross the line of the ball.
const CLEAR_M := 7.0
const ASIDE_MPS := 9.0
const FASTEST := 34.0
const SPRINT := 26.0
# From here on it is a race: the share of the way, and how fast the barrow is then.
const HONEST_FROM := 0.7
const HONEST_MPS := 18.0
const LAG_M := 1.2
# Its load flies this long and comes down this far ahead of the ball, so that whoever won sees it land.
const ARC_S := 1.0
const SPILL_AHEAD_M := 14.0
# Its lap of honour goes on ahead of the ball, but no further past the gate than there is room.
const RUN_OUT_M := 46.0
const TEASE_M := Vector2(-1.0, 4.0)
const TEASE_S := 2.6

const WAIT_S := 1.2
const GIVE_UP_S := 7.0
const LAP_M := 4.6
# Jumps for joy on the way round: how high, and how many.
const LAP_JUMP_M := 1.4
const LAP_JUMPS := 3
const LAP_S := 1.9
const TIP_S := 0.5
const FALL_S := 0.45
const KNOCK_GAP_S := 0.5

# Where the ground falls away before it, it does not roll down, it jumps: how steep the ground gets there and where it
# counts as level again, how far ahead it looks, and how fast it goes up.
const EDGE := Vector2(-0.12, -0.05)
const EDGE_AHEAD_M := 3.0
const JUMP_MPS := 7.0
const NOSE_UP := -0.4
const NOSE_DOWN := 0.3
# How deep it sits in water: the fat wheel carries it like a boat.
const DRAUGHT_M := 0.35

const ROUNDINGS := 3
# Whatever stands or lies in the way of the ball gets out of it: this long before, this far from its middle, this fast.
const WAY_S := 0.7
const WAY_M := 2.7
const WAY_MPS := 13.0

enum { REST, RACE, WAITS, BEATEN, LAP, FALLEN, HOME }

const KNOCKS := ["cartwheel", "spin", "leap", "nose"]

var state: int = REST
var pos := Vector3.ZERO
var yaw := 0.0
# Nose down is positive, leaning to its right is positive.
var pitch := 0.0
var roll := 0.0
var wheel := 0.0
# How far the tray is tipped out, 0 to 1, and whether anything is left in it.
var tipped := 0.0
var loaded := true
var spilt_at := Vector3.ZERO
var knock := ""
var knocks := 0
var wet := false
var t := 0.0
# What happened since the last read: [what, where].
var happened: Array = []

var _way := PackedVector2Array()
var _marks := PackedFloat32Array()
var _half := 6.0
var _floor: Callable
var _rng := RandomNumberGenerator.new()
var _s := 0.0
var _aside := 0.0
var _pace := 0.0
var _side := 1.0
var _still := 0.0
var _air := 0.0
var _air_v := 0.0
var _tumble := 0.0
var _downhill := false
var _touched := 0.0
var _raced := false
var _carry := 0.0
var _run_out := RUN_OUT_M
var _lap_m := LAP_M
var _lap_on := RUN_OUT_M
var _clock := 0.0
var _water: Callable
# Where it and what it carried come to rest, and how far they may go when they have to make way, no size for anywhere.
var _rest_in := Rect2()
var _give_way_in := Rect2()
# How it gets there from where the race ended.
var _shift := Vector3.ZERO
var _drift := Vector3.ZERO


# row: "way" the points from start to gate, "wide_m" how far to either side of it there is room, "run_out_m" how much
# clear ground there is past the gate, "lap_m" how wide its lap of honour is and "lap_on_m" how far that goes on,
# "rest_in" [x, z, width, depth] the ground where all of it comes to rest, "give_way_in" what it may use besides when the
# ball comes that way.
# water_at: how high the water stands at a point, -INF where it is dry.
func setup(row: Dictionary, seed_number: int, floor_at: Callable, water_at := Callable()) -> void:
	_rng.seed = hash([seed_number, "barrow"])
	_floor = floor_at
	_water = water_at
	var rest: Array = row.get("rest_in", [0.0, 0.0, 0.0, 0.0])
	_rest_in = Rect2(rest[0], rest[1], rest[2], rest[3])
	var spare: Array = row.get("give_way_in", rest)
	_give_way_in = Rect2(spare[0], spare[1], spare[2], spare[3])
	_half = float(row.get("wide_m", 6.0))
	_run_out = float(row.get("run_out_m", RUN_OUT_M))
	_lap_m = float(row.get("lap_m", LAP_M))
	_lap_on = float(row.get("lap_on_m", _run_out))
	_way.clear()
	_marks.clear()
	for at in _rounded(row["way"]):
		_marks.append(0.0 if _way.is_empty() else _marks[-1] + _way[-1].distance_to(at))
		_way.append(at)
	_side = 1.0 if _rng.randf() < 0.5 else -1.0
	_aside = _side * minf(BESIDE_M, _half)
	_s = 0.0
	_place()
	yaw = _heading(0.0)


# The points as a line without corners, so that what is beside it never jumps in a bend.
static func _rounded(points: Array) -> PackedVector2Array:
	var line := PackedVector2Array()
	for point: Array in points:
		line.append(Vector2(point[0], point[1]))
	for pass_ in ROUNDINGS:
		var softer := PackedVector2Array([line[0]])
		for i in range(1, line.size()):
			softer.append(line[i - 1].lerp(line[i], 0.25))
			softer.append(line[i - 1].lerp(line[i], 0.75))
		softer.append(line[-1])
		line = softer
	return line


# What carries it here: the ground, or the water over it.
func ground(at: Vector3) -> float:
	var dry := float(_floor.call(at.x, at.z))
	return maxf(dry, _surface(at, dry) - DRAUGHT_M)


func _surface(at: Vector3, dry: float) -> float:
	return float(_water.call(Vector3(at.x, dry + 0.1, at.z))) if _water.is_valid() else -INF


# How far something has to move so that the ball rolls by without touching it, zero when it does anyway. It stays where
# things may rest, and goes to the nearer side that has room.
func out_of_the_way(at: Vector3, ball: Vector3, velocity: Vector3) -> Vector3:
	var level := Vector3(velocity.x, 0.0, velocity.z)
	var from := Vector3(at.x - ball.x, 0.0, at.z - ball.z)
	if level.length() < 1.0 or ball.y - BALL_M > at.y + WAY_M:
		return Vector3.ZERO
	var right := level.normalized().cross(Vector3.UP)
	var ahead := from.dot(level.normalized())
	var off := from.dot(right)
	if ahead < -WAY_M or ahead > level.length() * WAY_S + WAY_M or absf(off) >= WAY_M:
		return Vector3.ZERO
	var best := Vector3.ZERO
	for side: float in [signf(off) if off != 0.0 else 1.0, -signf(off) if off != 0.0 else -1.0]:
		var move := right * (side * WAY_M - off)
		if _within(_give_way_in, at + move, Vector2.ZERO).distance_to(at + move) < 0.01:
			return move
		if best == Vector3.ZERO:
			best = move
	return _within(_give_way_in, at + best, Vector2.ZERO) - at


# The nearest ground to rest on, this far inside the edge of what there is.
func rest_near(at: Vector3, edge: Vector2) -> Vector3:
	return _within(_rest_in, at, edge)


static func _within(place: Rect2, at: Vector3, edge: Vector2) -> Vector3:
	if not place.has_area():
		return at
	var inside := place.grow_individual(-edge.x, -edge.y, -edge.x, -edge.y)
	return Vector3(clampf(at.x, inside.position.x, inside.end.x), at.y, clampf(at.z, inside.position.y, inside.end.y))


func length() -> float:
	return _marks[-1]


# How far the ball is along the way, and how far to its right.
func where(ball: Vector3) -> Vector2:
	var at := Vector2(ball.x, ball.z)
	var best := Vector2.ZERO
	var nearest := INF
	for i in range(1, _way.size()):
		var leg := _way[i] - _way[i - 1]
		var along := (at - _way[i - 1]).dot(leg.normalized())
		if i > 1:
			along = maxf(along, 0.0)
		if i < _way.size() - 1:
			along = minf(along, leg.length())
		var off := at - _way[i - 1] - leg.normalized() * along
		if off.length() < nearest:
			nearest = off.length()
			best = Vector2(_marks[i - 1] + along, off.dot(_right(leg.normalized())))
	return best


func step(dt: float, ball: Vector3, velocity: Vector3) -> void:
	if dt <= 0.0:
		return
	t += dt
	_clock += dt
	_touched -= dt
	var level := Vector3(velocity.x, 0.0, velocity.z)
	var seen := where(ball)
	var along := level.dot(_forward(seen.x))
	_still = _still + dt if level.length() < 1.5 else 0.0
	var before := pos
	match state:
		REST:
			_rest(dt, ball, seen, along)
		RACE:
			_race(dt, seen, along)
			_jump_at_an_edge()
		WAITS:
			_wait(dt, along)
		BEATEN:
			_beaten(dt, ball, velocity)
			_jump_at_an_edge()
		LAP:
			_lap(dt)
		FALLEN:
			roll = lerpf(roll, _side * PI * 0.5, 1.0 - exp(-dt / FALL_S * 4.0))
			wheel += _pace * dt * 2.0
			_pace *= exp(-0.9 * dt)
			pos = pos.move_toward(pos + out_of_the_way(pos, ball, velocity), WAY_MPS * dt)
		HOME:
			_run(dt, 9.0, _aside)
			if _s <= 0.0:
				_turn_to(REST)
	if state in [REST, WAITS, FALLEN]:
		pos.y = ground(pos)
	_float()
	_fly(dt)
	_look(dt, before)
	if state in [RACE, WAITS] and _touched <= 0.0 and pos.distance_to(ball - Vector3.UP * BALL_M) < BALL_M + WIDE_M:
		_hit()


func _float() -> void:
	var dry := float(_floor.call(pos.x, pos.z))
	var was := wet
	wet = _surface(pos, dry) - DRAUGHT_M > dry
	if wet and not was:
		happened.append(["splash", pos])


func _turn_to(next: int) -> void:
	state = next
	t = 0.0


# It has seen the ball: turns its nose to the way, and rocks to and fro until it is there.
func _rest(dt: float, ball: Vector3, seen: Vector2, along: float) -> void:
	var near := clampf(1.0 - pos.distance_to(ball) / SEE_M, 0.0, 1.0) if not _raced else 0.0
	pitch = lerpf(pitch, sin(_clock * (5.0 + near * 14.0)) * 0.16 * smoothstep(0.0, 0.3, near), 1.0 - exp(-12.0 * dt))
	# It goes to the side where the ball leaves room, before the ball is there.
	if near > 0.0 and seen.x < _s - CLEAR_M:
		_side = _room(seen.y)
		_aside = move_toward(_aside, clampf(seen.y + _side * BESIDE_M, -_half, _half), ASIDE_MPS * dt)
		_place()
	wheel += sin(_clock * (5.0 + near * 14.0)) * near * 5.0 * dt
	if _raced or along < START_MPS or absf(seen.y) > FAR_ASIDE_M or seen.x < START_M.x or seen.x > START_M.y:
		return
	_side = _room(seen.y)
	_pace = along * 0.6
	_turn_to(RACE)
	happened.append(["start", pos])


func _race(dt: float, seen: Vector2, along: float) -> void:
	if seen.x >= length() or _s >= length():
		_finish(seen.x >= length(), along)
		return
	if absf(seen.y) > FAR_ASIDE_M or absf(seen.x - _s) > SEE_M:
		_give_up()
		return
	if _still > WAIT_S:
		_turn_to(WAITS)
		return
	var want := 0.0
	if _s < length() * HONEST_FROM:
		var tease := lerpf(TEASE_M.x, TEASE_M.y, 0.5 + 0.5 * sin(t * TAU / TEASE_S))
		want = maxf(along, 0.0) + (seen.x + tease - _s) * 2.2
	else:
		want = maxf(HONEST_MPS, along + (seen.x - LAG_M - _s) * 5.0 if _s < seen.x else 0.0)
	# Beside the ball, on the side with room. No room left there: it sprints clear first and then cuts across.
	var clear := absf(_s - seen.x) > CLEAR_M
	if clear:
		_side = _room(seen.y)
	elif _side * seen.y + LEAST_M > _half:
		want = maxf(want, along + (seen.x + CLEAR_M + 2.0 - _s) * 4.0)
	_pace = move_toward(_pace, clampf(want, 0.0, FASTEST), SPRINT * dt)
	var aside := clampf(seen.y + _side * BESIDE_M, -_half, _half)
	if not clear and _side * (aside - seen.y) < LEAST_M:
		aside = seen.y + _side * LEAST_M
	_run(dt, _pace, aside)


# The ball stands about. So it does small circles on the spot: come on.
func _wait(dt: float, along: float) -> void:
	yaw += dt * 5.0
	wheel += dt * 9.0
	pitch = sin(t * 11.0) * 0.12
	if along > START_MPS:
		_turn_to(RACE)
	elif t > GIVE_UP_S:
		_give_up()


func _give_up() -> void:
	_turn_to(HOME)
	happened.append(["gives_up", pos])


func _finish(ball_first: bool, along: float) -> void:
	_raced = true
	_carry = maxf(along, 0.0)
	_shift = Vector3.ZERO
	_drift = Vector3.ZERO
	if not ball_first:
		var end := pos + _forward(_s) * minf(_carry * LAP_S, _lap_on)
		_drift = (rest_near(end, Vector2.ONE) - end) / LAP_S
	_turn_to(BEATEN if ball_first else LAP)
	happened.append(["beaten" if ball_first else "wins", pos])


# Stops dead on its nose, and everything falls out.
func _beaten(dt: float, ball: Vector3, velocity: Vector3) -> void:
	_pace = move_toward(_pace, 0.0, 40.0 * dt)
	_s += _pace * dt
	_place()
	var off := rest_near(pos + _shift, Vector2.ONE) - pos
	_shift = _shift.move_toward(Vector3(off.x, 0.0, off.z), ASIDE_MPS * dt)
	_shift = _shift.move_toward(_shift + out_of_the_way(pos + _shift, ball, velocity), (ASIDE_MPS + WAY_MPS) * dt)
	pos += _shift
	pos.y = ground(pos)
	tipped = minf(tipped + dt / TIP_S, 1.0)
	pitch = smoothstep(0.0, 1.0, tipped) * 0.75
	if loaded:
		loaded = false
		var to := pos + _forward(_s) * minf(_carry * ARC_S + SPILL_AHEAD_M, _run_out)
		to.y = ground(to)
		spilt_at = to
		happened.append(["tips", to])


func _lap(dt: float) -> void:
	var turn := t / LAP_S
	if turn >= 1.0:
		_turn_to(FALLEN)
		pos.y = ground(pos)
		happened.append(["falls", pos])
		return
	_pace = TAU * _lap_m / LAP_S
	yaw += _side * -TAU / LAP_S * dt
	var on := minf(_carry, _lap_on / LAP_S) * dt
	pos += Vector3(sin(yaw), 0.0, cos(yaw)) * _pace * dt + _forward(_s) * on + _drift * dt
	pos.y = ground(pos) + LAP_JUMP_M * absf(sin(PI * LAP_JUMPS * turn))
	wheel += _pace * dt * 2.0
	# Prouder and prouder, until it is too much.
	roll = sin(t * 15.0) * 0.35 * turn
	pitch = -0.35 * smoothstep(0.0, 0.3, turn)


func _run(dt: float, pace: float, aside: float) -> void:
	_s = _s + pace * dt if state != HOME else maxf(_s - pace * dt, 0.0)
	_aside = move_toward(_aside, aside, ASIDE_MPS * dt)
	wheel += pace * dt * 2.0
	_place()


func _jump_at_an_edge() -> void:
	var slope := (ground(pos + _forward(_s) * EDGE_AHEAD_M) - pos.y) / EDGE_AHEAD_M
	if slope > EDGE.y:
		_downhill = false
	elif slope < EDGE.x and not _downhill:
		_downhill = true
		if _air > 0.0 or _air_v > 0.0:
			return
		# Its height counts from the ground, which falls away under it.
		_air_v = JUMP_MPS - slope * _pace
		happened.append(["jumps", pos])


func _hit() -> void:
	_touched = KNOCK_GAP_S
	var kinds := KNOCKS.filter(func(kind: String) -> bool: return kind != knock)
	knock = kinds[_rng.randi() % kinds.size()]
	knocks += 1
	_air_v = {"cartwheel": 8.0, "spin": 5.0, "leap": 11.0, "nose": 6.0}[knock]
	_tumble = 1.0
	happened.append(["knock", pos])


# Off the ground after a knock, with one whole turn on the way, and down on its wheel again.
func _fly(dt: float) -> void:
	if _air <= 0.0 and _air_v <= 0.0:
		return
	var whole := 2.0 * float({"cartwheel": 8.0, "spin": 5.0, "leap": 11.0, "nose": 6.0}.get(knock, JUMP_MPS)) / GRAVITY
	_air += _air_v * dt
	_air_v -= GRAVITY * dt
	_tumble = maxf(_tumble - dt / whole, 0.0)
	if _air <= 0.0:
		_air = 0.0
		_air_v = 0.0
		_tumble = 0.0
		happened.append(["lands", pos])
	pos.y += _air


# How the turn after a knock looks, on top of how it stands: pitch, yaw, roll.
func tumble() -> Vector3:
	var turn := (1.0 - _tumble) * TAU if _tumble > 0.0 else 0.0
	match knock:
		"cartwheel":
			return Vector3(0.0, 0.0, turn * _side)
		"spin":
			return Vector3(0.0, turn * 2.0, 0.0)
		"nose":
			return Vector3(turn, 0.0, 0.0)
	return Vector3(sin(turn) * 0.5, 0.0, 0.0)


func _look(dt: float, before: Vector3) -> void:
	if not state in [RACE, HOME]:
		return
	var moved := pos - before
	var flat := Vector2(moved.x, moved.z)
	if flat.length() > 0.5 * dt:
		yaw = lerp_angle(yaw, atan2(flat.x, flat.y), 1.0 - exp(-10.0 * dt))
	# Leans into the bend, and rears a little when it sprints.
	roll = lerpf(roll, clampf(angle_difference(_heading(_s), yaw) * 0.8, -0.4, 0.4) + sin(_clock * 21.0) * 0.04, 1.0 - exp(-9.0 * dt))
	var nose := sin(_clock * 17.0) * 0.05 - 0.06
	if _air > 0.0 and _tumble <= 0.0:
		nose = NOSE_UP if _air_v > 0.0 else NOSE_DOWN
	pitch = lerpf(pitch, nose, 1.0 - exp(-9.0 * dt))


func _room(ball_aside: float) -> float:
	return _side if _side * ball_aside + BESIDE_M <= _half else -_side


func _place() -> void:
	var at := _point(_s) + _right(_flat_way(_s)) * _aside
	pos = Vector3(at.x, 0.0, at.y)
	pos.y = ground(pos)


func _leg(s: float) -> int:
	for i in range(1, _way.size() - 1):
		if s < _marks[i]:
			return i
	return _way.size() - 1


func _flat_way(s: float) -> Vector2:
	var i := _leg(s)
	return (_way[i] - _way[i - 1]).normalized()


func _point(s: float) -> Vector2:
	var i := _leg(s)
	return _way[i - 1] + (_way[i] - _way[i - 1]).normalized() * (s - _marks[i - 1])


func _forward(s: float) -> Vector3:
	var way := _flat_way(s)
	return Vector3(way.x, 0.0, way.y)


func _heading(s: float) -> float:
	var way := _flat_way(s)
	return atan2(way.x, way.y)


# To the right when looking along the way, seen from above with +Z ahead and +X to the left.
static func _right(way: Vector2) -> Vector2:
	return Vector2(-way.y, way.x)
