extends RefCounted

# The seconds after a cage breaks open. Whoever sat in it is flung out in a high arc ahead of the ball, runs half
# ahead of it on the side with more room, does the one thing people remember, then turns off and goes home. A fast ball
# overtakes them, so the arc is longer then. They are never on the ball's line and have no body: the ball is not touched.
# From a cage that hangs over a drop they are flung back instead, to the ground it hangs from, and wait there until the ball is far off.

const GRAVITY := 18.0
const AHEAD_M := 4.5
# Further ahead of a ball they cannot keep up with, for every m/s it is faster than they are.
const LEAD_S := 0.4
const OUT_M := 3.8
const CLEAR_M := 2.4
# How much further from the ball a side has to be in the picture to be chosen for it.
const CLEARER_M := 1.0
const RUN_MPS := 18.0
const GO_MPS := 8.0
const ACT_AFTER_S := 0.35
const ACT_S := 1.0
const SHOW_S := 3.0
const GONE_M := 45.0
const GONE_S := 7.0
const TURN_RATE := 9.0
const LOOK_AHEAD := [0.0, 12.0, 24.0, 36.0]
const STEP_UP := 0.9
# Ground that falls or rises more than this within one stride of STRIDE_M ends there: an edge or a wall.
const EDGE_M := 2.0
const STRIDE_M := 2.0
# Flung back from over a drop: how far in from the edge they stand, how long the flight is, and how far under them the
# ball may still be when they do their one thing.
const EDGE_ROOM_M := 1.5
const BACK_AIR_S := 1.0
const BALL_BELOW_M := 4.0
# In a room: how far in and how far beside its middle they stand, and how far from its wall.
const ROOM_IN_M := 3.0
const ROOM_BESIDE_M := 3.8
const ROOM_WALL_M := 1.2
# A ball further off than this has left the room.
const LEFT_M := 8.0

enum { FLUNG, RUN, GO, GONE }

var state := FLUNG
var t := 0.0
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var side := 1.0
# How far through the one thing they do, below 0 before it begins, 1 when it is done.
var act := -1.0
var spin := 0.0

var _floor: Callable
var _way := Vector3.BACK
var _pace := 0.0
var _air_s := 1.0
var _act_t := -1.0
# Where they wait after being flung back. Vector3.INF while they run with the ball.
var _spot := Vector3.INF
var _in_room := false
# When they began to run with the ball.
var _from_t := 0.0


# floor_at: how high the ground is at x, z. velocity: the ball's, as the cage breaks. look: where the camera faces.
func setup(at: Vector3, ball: Vector3, velocity: Vector3, floor_at: Callable, look := Vector3.ZERO) -> void:
	_floor = floor_at
	pos = at
	var level := _flat(velocity)
	_pace = level.length()
	if level.length() > 1.0:
		_way = level.normalized()
	elif _flat(at - ball).length() > 0.2:
		_way = _flat(at - ball).normalized()
	side = roomier_side(floor_at, ball, _way, _clearer_side(look, signf((at - ball).dot(_across()))))
	_air_s = clampf(0.6 + level.length() * 0.034, 0.7, 1.45)
	var land := _place(ball + level * _air_s)
	vel = _flat(land - at) / _air_s + Vector3.UP * ((_ground(land) - at.y) / _air_s + GRAVITY * _air_s * 0.5)
	yaw = atan2(_way.x, _way.z)


# After setup, for a cage that was hanging out over a drop. home: the ring on the ground it hangs from. They land as near
# the edge there as they can stand, beside the way the cage was flung at.
func stand_back(home: Vector3) -> void:
	var out := _flat(pos - home)
	if out.length() < 0.5:
		return
	_way = out.normalized()
	var back := _firm(_firm(home, _way, out.length()), -_way, EDGE_ROOM_M)
	if _firm(back, _across() * side, OUT_M).distance_to(back) < OUT_M - 0.5:
		side = -side
	_fly_to(_firm(back, _across() * side, OUT_M))


# After setup, for somebody who gets up in a room the ball has just broken into. door: the middle of the broken wall on
# the ground. in_way: the way into the room. half_wide: half the width of the room. They land inside, to one side of the
# ball and ahead of it, and wait there. If the ball leaves before they have done their one thing, they run after it.
func get_up_in(door: Vector3, in_way: Vector3, half_wide: float) -> void:
	_way = _flat(in_way).normalized()
	_in_room = true
	_fly_to(_firm(_firm(door, _way, ROOM_IN_M), _across() * side, clampf(half_wide - ROOM_WALL_M, CLEAR_M, ROOM_BESIDE_M)))


func _fly_to(spot: Vector3) -> void:
	_spot = spot
	_air_s = BACK_AIR_S
	vel = _flat(_spot - pos) / _air_s + Vector3.UP * ((_spot.y - pos.y) / _air_s + GRAVITY * _air_s * 0.5)
	yaw = atan2(_way.x, _way.z)


# +1 right of the way, -1 left. The side whose ground is walkable further out; where both are alike, the side given.
static func roomier_side(floor_at: Callable, ball: Vector3, way: Vector3, otherwise: float) -> float:
	var across := way.cross(Vector3.UP)
	var room := {1.0: 0, -1.0: 0}
	for turn: float in room:
		for ahead: float in LOOK_AHEAD:
			var at := ball + way * ahead
			var last := float(floor_at.call(at.x, at.z))
			for out in range(1, 13):
				at += across * turn
				var now := float(floor_at.call(at.x, at.z))
				if absf(now - last) > STEP_UP:
					break
				last = now
				room[turn] += 1
	if absi(room[1.0] - room[-1.0]) < LOOK_AHEAD.size() * 2:
		return 1.0 if otherwise >= 0.0 else -1.0
	return 1.0 if room[1.0] > room[-1.0] else -1.0


# The side on which the ball does not hide them, for a ball that rolls across the picture. Else the side given.
func _clearer_side(look: Vector3, otherwise: float) -> float:
	var right := _flat(look).cross(Vector3.UP).normalized()
	var ahead := _way.dot(right) * AHEAD_M
	var out := _across().dot(right) * OUT_M
	if absf(absf(ahead + out) - absf(ahead - out)) < CLEARER_M:
		return otherwise
	return 1.0 if absf(ahead + out) > absf(ahead - out) else -1.0


func step(dt: float, ball: Vector3, velocity: Vector3) -> void:
	if state == GONE or dt <= 0.0:
		return
	t += dt
	var level := _flat(velocity)
	_pace = level.length()
	if level.length() > 1.5 and not _spot.is_finite():
		_way = _way.rotated(Vector3.UP, _way.signed_angle_to(level, Vector3.UP) * (1.0 - exp(-TURN_RATE * dt))).normalized()
	match state:
		FLUNG:
			_flung(dt, ball, level)
		RUN:
			if _spot.is_finite():
				_wait(dt, ball)
			else:
				_run(dt, ball, level)
		GO:
			_go(dt, ball)
	if _act_t >= 0.0:
		_act_t += dt
		act = clampf(_act_t / ACT_S, 0.0, 1.0)


func _flung(dt: float, ball: Vector3, level: Vector3) -> void:
	var left := maxf(_air_s - t, 0.08)
	var want := _flat(_place(ball + level * left) - pos) / left
	var now := _flat(vel).move_toward(want, 45.0 * dt)
	vel = Vector3(now.x, vel.y - GRAVITY * dt, now.z)
	pos += vel * dt
	spin = TAU * clampf(t / _air_s, 0.0, 1.0)
	if t > _air_s + 0.4:
		pos = _place(ball)
	if vel.y < 0.0 and pos.y <= _ground(pos):
		pos.y = _ground(pos)
		spin = 0.0
		state = RUN
		_act_t = -ACT_AFTER_S


func _run(dt: float, ball: Vector3, level: Vector3) -> void:
	if _act_t < 0.0 and (not _in_room or _flat(ball - pos).length() < LEFT_M):
		_act_t = minf(_act_t + dt, 0.0)
	var to := _flat(_place(ball) - pos)
	var want := (level + to * 3.0).limit_length(RUN_MPS)
	# Out of the ball's line first, whatever else.
	var out := (pos - ball).dot(_across()) * side
	if out < CLEAR_M:
		want = (want - _across() * want.dot(_across()) + _across() * side * 14.0).limit_length(RUN_MPS)
	_walk(dt, want, 70.0)
	# To the ball first, then the one thing they do, then ahead again.
	if level.length() < 3.0 or act < 1.0:
		_face(ball - pos, 14.0, dt)
	else:
		_face(_flat(vel), 9.0, dt)
	if t - _from_t > SHOW_S or (pos - ball).dot(_way) < -6.0 and not _in_room:
		state = GO


# Where they landed. The ball is below the drop or far off: they do their one thing when it is up again, towards it.
func _wait(dt: float, ball: Vector3) -> void:
	if _in_room and act < 0.0 and _flat(ball - _spot).length() > LEFT_M:
		_spot = Vector3.INF
		_from_t = t
		return
	if _act_t < 0.0 and (ball.y > pos.y - BALL_BELOW_M or t > SHOW_S):
		_act_t = minf(_act_t + dt, 0.0)
	_walk(dt, (_flat(_spot - pos) * 3.0).limit_length(RUN_MPS), 70.0)
	_face(ball - pos, 14.0, dt)
	# They do not walk off a mesa: they are only taken away once the ball cannot make them out.
	if t > SHOW_S + GONE_S and _flat(pos - ball).length() > GONE_M:
		state = GONE


func _go(dt: float, ball: Vector3) -> void:
	_walk(dt, (_across() * side - _way * 0.35).normalized() * GO_MPS, 30.0)
	_face(_flat(vel), 6.0, dt)
	if _flat(pos - ball).length() > GONE_M or t > SHOW_S + GONE_S:
		state = GONE


func _walk(dt: float, want: Vector3, pull: float) -> void:
	var now := _flat(vel).move_toward(want, pull * dt)
	var next := pos + now * dt
	var rise := _ground(next) - pos.y
	if rise > maxf(STEP_UP, now.length() * dt * 1.5) or rise < -EDGE_M:
		now = Vector3.ZERO
		next = pos
	vel = now
	pos = Vector3(next.x, move_toward(pos.y, _ground(next), maxf(12.0, now.length() * 2.0) * dt), next.z)


# Where they want to be: beside the ball's line and ahead of it, as far as the ground carries them there.
func _place(ball: Vector3) -> Vector3:
	if _spot.is_finite():
		return _spot
	var out := _firm(ball, _across() * side, OUT_M)
	return _firm(out, _way, AHEAD_M + maxf(0.0, _pace - RUN_MPS) * LEAD_S)


func _firm(from: Vector3, way: Vector3, far: float) -> Vector3:
	var at := Vector3(from.x, _ground(from), from.z)
	var gone := 0.0
	while gone < far:
		var next := at + way * minf(STRIDE_M, far - gone)
		next.y = _ground(next)
		if absf(next.y - at.y) > EDGE_M:
			break
		at = next
		gone += STRIDE_M
	return at


func _face(to: Vector3, rate: float, dt: float) -> void:
	if Vector2(to.x, to.z).length() > 0.1:
		yaw = lerp_angle(yaw, atan2(to.x, to.z), 1.0 - exp(-rate * dt))


func _across() -> Vector3:
	return _way.cross(Vector3.UP)


func _ground(at: Vector3) -> float:
	return float(_floor.call(at.x, at.z))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
