extends RefCounted

# After a crash he stands in the wall long enough to be read, then backs out the way he came until the
# whole hull is on the flat floor. A ball behind him is never pushed: he waits a moment for it to go,
# then slides along the wall past it and backs out beside it. A ball that keeps rolling into his way
# cannot hold him either: he lifts off, goes over it, and comes down where it is not.

const Tuning := preload("res://src/movement/tuning.gd")

const HOLD_S := 1.5
# From the first move until the whole hull is off the wall, with nothing in the way.
const CLEAR_S := 1.4
const SIDE_AFTER_S := 0.7
const PUSH := 34.0
const STOP := 40.0
const TOP := 28.0
const FARTHEST := 48.0
const SIDE_TOP := 14.0
# From here on nothing holds him in the wall.
const OVER_AFTER_S := 2.9
const HOVER := 4.0
# High enough to pass over the ball.
const OVER_BALL := 2.0 * Tuning.RADIUS + 0.6
const LIFT := 14.0
const SINK := 9.0
# Over a ball he flies on this fast at least. The way left can be short, and he would crawl through the air for seconds.
const OVER_PACE := 16.0
const DRIFT := 9.0
const BALL_GAP := 0.75
const OVERHEAD := 14.0
const SPARE := 8.0
# Over a ball he may have to fly on by his own length before there is room to come down.
const FLY_ON := 14.0
const WIDTH := Tuning.RADIUS + BALL_GAP

var _arena
var _from := Vector3.ZERO
var _back := Vector3.ZERO
var _side := Vector3.ZERO
var _half := Vector2.ZERO
# The ball, across his line and back along it.
var _ball := Vector2.INF
var _room := 0.0
var _age := 0.0
var _waited := 0.0
var _gone := 0.0
var _speed := 0.0
var _pace := 0.0
var _length := 0.0
var _shift := 0.0
var _shift_speed := 0.0
var _shift_to := 0.0
var _on := false
var _over := false
var _height := 0.0
var _climb := 0.0


# `room` is the length of the run that ended here: behind him it is free of masts.
func begin(arena, at: Vector3, heading: Vector3, half: Vector2, room: float) -> void:
	_arena = arena
	_from = at
	_back = -heading
	_side = heading.cross(Vector3.UP).normalized()
	_ball = Vector2.INF
	_half = half
	_room = room
	_age = 0.0
	_waited = 0.0
	_gone = 0.0
	_speed = 0.0
	_shift = 0.0
	_shift_speed = 0.0
	_shift_to = 0.0
	_over = false
	_height = 0.0
	_climb = 0.0
	_on = true
	# Where a mast stands behind the start of his run, he leaves along the nearest line without one.
	if not _plan():
		_pass_beside(0.0, 0.0)


func stop() -> void:
	_on = false


# Nobody needs to read him in the wall now: he has been rammed, or he got the ball. In `seconds` he goes over a ball
# that still lies in his way.
func hurry(seconds: float) -> void:
	_age = maxf(_age, OVER_AFTER_S - seconds)


func busy() -> bool:
	return _on


# Over the ground while he passes over a ball.
func height() -> float:
	return _height if _on else 0.0


# Still in the wall, or held there by a ball.
func walled() -> bool:
	return _on and not off_wall(_arena, _place(), _back, _half)


static func off_wall(arena, at: Vector3, heading: Vector3, half: Vector2) -> bool:
	var side := heading.cross(Vector3.UP).normalized()
	for along: float in [-half.y, half.y]:
		for across: float in [-half.x, half.x]:
			if arena.radius_of(at + heading * along + side * across) > arena.FLOOR_R:
				return false
	return true


# Where he stands after this step.
func step(delta: float, ball: Vector3) -> Vector3:
	_age += delta
	if not _on or _age < HOLD_S:
		return _from
	var to_ball := (ball - _from).slide(Vector3.UP)
	_ball = Vector2(to_ball.dot(_side), to_ball.dot(_back))
	var behind := to_ball.dot(_back) - _gone - _half.y - Tuning.RADIUS
	var across := to_ball.dot(_side) - _shift
	var width := _half.x + WIDTH
	# A ball in the air far above him is in nobody's way.
	var in_way := ball.y - _from.y < OVERHEAD and absf(across) < width and behind > -2.0 * _half.y - 2.0 * Tuning.RADIUS and behind < _length - _gone + BALL_GAP
	if in_way and not _over and _age >= OVER_AFTER_S and walled():
		_over = true
		_shift_to = _shift
		if not _plan():
			_pass_beside(_shift, 0.0)
	if _over:
		_hover(delta)
	if in_way and not (_over and _height > OVER_BALL):
		_waited += delta
		_speed = maxf(0.0, _speed - STOP * delta)
		if _waited >= SIDE_AFTER_S and not _over and _speed == 0.0 and is_equal_approx(_shift_to, _shift):
			_pass_beside(to_ball.dot(_side), width)
	else:
		var left := _length - _gone
		_speed = minf(minf(_speed + PUSH * delta, _pace), sqrt(2.0 * PUSH * maxf(left, 0.0)))
	_gone = minf(_length, _gone + _speed * delta)
	var owed := _shift_to - _shift
	if absf(owed) > 0.001:
		_shift_speed = minf(minf(_shift_speed + PUSH * delta, SIDE_TOP), sqrt(2.0 * PUSH * absf(owed)))
		_shift = move_toward(_shift, _shift_to, maxf(_shift_speed, 0.5) * delta)
	else:
		_shift = _shift_to
		_shift_speed = 0.0
	if _length - _gone < 0.02 and is_equal_approx(_shift, _shift_to) and _height == 0.0:
		_on = false
	return _place()


# Up while the ball is anywhere near his way, down once it is clear of him. Never onto it: with a ball
# below him he drifts on.
func _hover(delta: float) -> void:
	var under := _on_ball(_shift, _gone)
	var climb := -SINK if _length - _gone < 0.02 and not under else LIFT
	_climb = move_toward(_climb, climb, 60.0 * delta)
	_height = clampf(_height + _climb * delta, 0.0, HOVER)
	if _height == 0.0 or _height == HOVER:
		_climb = 0.0
	if not under or _length - _gone >= 0.5 or _height <= OVER_BALL:
		return
	var on := _length + DRIFT * delta
	if _arena.stands_clear(_from + _side * _shift + _back * on, _back, _half):
		_length = on
	elif is_equal_approx(_shift, _shift_to):
		_pass_beside(_ball.x, _half.x + WIDTH)


# Whether the hull would stand on the ball here.
func _on_ball(shift: float, gone: float) -> bool:
	return absf(_ball.x - shift) < _half.x + WIDTH and absf(_ball.y - gone) < _half.y + WIDTH


func _place() -> Vector3:
	return _from + _back * _gone + _side * _shift


# How far back he has to go from this line, and how briskly.
func _plan() -> bool:
	var line := _from + _side * _shift_to
	var clear := _gone
	while clear < FARTHEST and not off_wall(_arena, line + _back * clear, _back, _half):
		clear += 0.25
	# A line that only skims the rim never has the whole hull on the flat.
	var reaches := clear < FARTHEST
	var way := minf(clear - _gone, PUSH * CLEAR_S * CLEAR_S * 0.5)
	_pace = clampf(PUSH * (CLEAR_S - sqrt(maxf(CLEAR_S * CLEAR_S - 2.0 * way / PUSH, 0.0))), OVER_PACE if _over else 2.0, TOP)
	# With room to roll out he leaves the wall at full pace. Before a mast or a ramp he brakes sooner.
	var least := clear + _pace * _pace / (2.0 * PUSH)
	var stops: Array[float] = []
	for k in roundi((SPARE + (FLY_ON if _over else 0.0)) * 2.0) + 1:
		stops.append(least + k * 0.5)
	for k in ceili((least - clear) * 2.0):
		stops.append(maxf(clear, least - (k + 1) * 0.5))
	for stop in stops:
		_length = stop
		if reaches and not (_over and _on_ball(_shift_to, _length)) and _arena.stands_clear(line + _back * _length, _back, _half) \
				and (_shift_to == 0.0 and _length <= _room or _arena.lane_misses_masts(line, _back, _length, _half)):
			return true
	_length = least
	return false


# The nearest line along the wall that leaves the ball beside the hull.
func _pass_beside(ball_across: float, width: float) -> void:
	var was := _shift_to
	var ways: Array[float] = []
	for more in 5:
		for side: float in [-1.0, 1.0]:
			ways.append(ball_across + side * (width + 0.25 + more * 2.0))
	ways.sort_custom(func(a, b): return absf(a - was) < absf(b - was))
	for way in ways:
		_shift_to = way
		if _arena.stands_clear(_place() + _side * (way - _shift), _back, _half) and _plan():
			_waited = 0.0
			return
	_shift_to = was
	_plan()
