extends RefCounted

# The net under a park with open sky. It takes a falling ball, slows it, and throws it back up
# toward a deck it can land on. It only ever adds force, and the camera is never touched. A ball
# that is heading for a deck keeps its own way, and one that would pass a deck's side is pushed over
# to it with no speed taken off. With decks only behind it, the ball is pushed over to one side and swings round
# to them, throw by throw, at full speed. If a cliff stands close ahead, the net holds the
# ball's speed back until it is over the edge, and then gives all of it back.

const CATCH := "net_catch"
const THROW := "net_throw"

const IDLE := ""
const FALLING := "falling"
const RISING := "rising"
const SENDING := "sending"

const CATCH_DEPTH_M := 16.0
const CATCH_ACCEL := 90.0
const THROW_ACCEL := 200.0
const SEND_ACCEL := 60.0
const HOLD_ACCEL := 140.0
const RIM_CLEAR_M := 3.0
const RAYS := 16
const STEP_M := 12.0
const REACH_M := 300.0
const CLIFF_STEP_M := 3.0
const CLIFF_REACH_M := 90.0
const CLIFF_GAP_M := 6.0
const NO_WAY_OVER_S := 3.0
const SIDE_RAYS := 3
const SIDE_SHARE := 0.25
const OWN_WAY_DOT := 0.7
const OWN_WAY_SPEED := 6.0
const BOUNCE_SPEED := 26.0
const BOUNCE_REACH_M := 45.0

var state := IDLE
var dir := Vector3.ZERO
var facts: Array[String] = []
var _net_y := 0.0
var _up := 0.0
var _out := 0.0
var _gravity := 0.0
var _heights := Callable()
var _stop_accel := 0.0
var _own := Vector3.ZERO
var _own_limit := INF
var _send_speed := 0.0
var _send_above := -INF


# `heights` takes a PackedVector2Array of (x, z) and gives the ground height under each.
func _init(air: Dictionary, gravity: float, heights: Callable) -> void:
	_net_y = float(air["net_y"])
	_up = float(air["throw_up"])
	_out = float(air["throw_out"])
	_gravity = gravity
	_heights = heights


static func made_for(map, gravity: float, heights: Callable) -> RefCounted:
	var air: Dictionary = map.air() if map != null and map.has_method("air") else {}
	return load("res://src/world/catch_net.gd").new(air, gravity, heights) if air.has("net_y") else null


func reset() -> void:
	state = IDLE
	facts.clear()


# The push for this tick. `facts` holds what a listener should hear about it.
func step(delta: float, ball: Vector3, velocity: Vector3, facing: Vector3) -> Vector3:
	facts.clear()
	if delta <= 0.0:
		return Vector3.ZERO
	if state == IDLE:
		if ball.y >= _net_y or float(_heights.call(PackedVector2Array([Vector2(ball.x, ball.z)]))[0]) >= _net_y:
			return Vector3.ZERO
		state = FALLING
		_stop_accel = maxf(CATCH_ACCEL, velocity.y * velocity.y / (2.0 * CATCH_DEPTH_M))
		_choose_way(ball, velocity, facing)
		facts.append(CATCH)
	if state == FALLING:
		if velocity.y < 0.0:
			return Vector3.UP * (minf(_stop_accel, -velocity.y / delta) + _gravity) + _held(delta, velocity)
		state = RISING
		facts.append(THROW)
	var up := 0.0
	if state == RISING:
		if velocity.y < _up - 0.5:
			up = minf(THROW_ACCEL, (_up - velocity.y) / delta) + _gravity
		else:
			state = SENDING
	if state == SENDING and velocity.y <= 0.0:
		state = IDLE
		return Vector3.ZERO
	if ball.y < _send_above:
		return Vector3.UP * up + _held(delta, velocity)
	var short := _send_speed - velocity.dot(dir)
	return Vector3.UP * up + dir * clampf(short / delta, 0.0, SEND_ACCEL)


func _held(delta: float, velocity: Vector3) -> Vector3:
	return -_own * clampf((velocity.dot(_own) - _own_limit) / delta, 0.0, HOLD_ACCEL)


# Its own way if that meets a deck, else toward the deck ahead, else the nearest one a throw can reach.
func _choose_way(ball: Vector3, velocity: Vector3, facing: Vector3) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var face := Vector3(facing.x, 0.0, facing.z)
	face = face.normalized() if face.length_squared() > 0.0001 else Vector3.FORWARD
	# A slow ball moving away from the wall it looks at has just come off that wall: it wants to go on, not back.
	var bounced := flat.length() < BOUNCE_SPEED and flat.dot(face) < 0.0 and _wall_ahead(ball, face)
	var has_way := flat.length() >= OWN_WAY_SPEED and not bounced
	_own = flat.normalized() if has_way else face
	var steps := int(REACH_M / STEP_M)
	var points := PackedVector2Array()
	for r in RAYS:
		var way := _own.rotated(Vector3.UP, TAU * r / RAYS)
		for s in steps:
			var p := ball + way * STEP_M * (s + 1)
			points.append(Vector2(p.x, p.z))
	var cliff_from := points.size()
	for s in int(CLIFF_REACH_M / CLIFF_STEP_M):
		var p := ball + _own * CLIFF_STEP_M * (s + 1)
		points.append(Vector2(p.x, p.z))
	var ground: Variant = _heights.call(points)
	var top := _net_y + _up * _up / (2.0 * _gravity) - RIM_CLEAR_M * 2.0
	dir = _own
	_send_speed = _out
	_send_above = -INF
	_own_limit = INF
	var far: Array[float] = []
	var high: Array[float] = []
	for r in RAYS:
		far.append(REACH_M)
		high.append(-INF)
		for s in steps:
			var h := float(ground[r * steps + s])
			if h > _net_y:
				if h <= top:
					far[r] = STEP_M * (s + 1)
					high[r] = h
				break
	var best := INF
	for r in RAYS:
		if high[r] == -INF:
			continue
		var way := _own.rotated(Vector3.UP, TAU * r / RAYS)
		var ahead := _own.dot(way) >= OWN_WAY_DOT
		# A way with deck on both sides of it leads onto the deck, not along its edge.
		var cost := far[r] - (REACH_M * SIDE_RAYS if ahead else 0.0)
		for k in range(1, SIDE_RAYS + 1):
			cost += SIDE_SHARE * (far[(r + k) % RAYS] + far[r - k])
		if cost < best:
			best = cost
			dir = way
			_send_speed = _out
			if ahead and high[0] > -INF:
				dir = _own
				_send_speed = maxf(_out, flat.dot(_own))
			elif ahead and flat.dot(_own) > _out:
				# Only a push from the side: all the speed it brought stays on its own way.
				dir = (way - _own * way.dot(_own)).normalized()
				_send_speed = minf(_out, flat.length() * tan(_own.angle_to(way)))
			elif has_way and _own.dot(way) < 0.0:
				var side := way - _own * way.dot(_own)
				if side.length_squared() < 0.0001:
					side = _own.rotated(Vector3.UP, TAU * 0.25 * (1.0 if far[r - 1] <= far[r + 1] else -1.0))
				dir = side.normalized()
			_send_above = high[r] + RIM_CLEAR_M if far[r] <= CLIFF_REACH_M * 0.5 else -INF
	for i in range(cliff_from, points.size()):
		var h := float(ground[i])
		if h > _net_y:
			var gap := maxf(0.0, CLIFF_STEP_M * (i - cliff_from + 1) - CLIFF_GAP_M)
			_own_limit = gap / _seconds_to(h + RIM_CLEAR_M, ball.y, velocity.y)
			if flat.length() > _own_limit:
				_send_above = maxf(_send_above, h + RIM_CLEAR_M)
			break


func _wall_ahead(ball: Vector3, face: Vector3) -> bool:
	var points := PackedVector2Array()
	for s in int(BOUNCE_REACH_M / CLIFF_STEP_M):
		var p := ball + face * CLIFF_STEP_M * (s + 1)
		points.append(Vector2(p.x, p.z))
	var ground: Variant = _heights.call(points)
	for i in points.size():
		if float(ground[i]) > _net_y:
			return true
	return false


# How long a ball caught here takes to come back up past `height`.
func _seconds_to(height: float, y: float, fall: float) -> float:
	var sink := fall * fall / (2.0 * _stop_accel) if fall < 0.0 else 0.0
	var thrown_from := y - sink + _up * _up / (2.0 * THROW_ACCEL)
	var left := maxf(0.0, height - thrown_from)
	var spare := _up * _up - 2.0 * _gravity * left
	if spare < 0.0:
		return NO_WAY_OVER_S
	return absf(minf(fall, 0.0)) / _stop_accel + _up / THROW_ACCEL + (_up - sqrt(spare)) / _gravity
