extends RefCounted

# The net under a park with open sky. It takes a falling ball, slows its fall, and throws it back up toward a deck it can
# land on. It only ever adds force, and the camera is never touched. The ball keeps its own line and its own speed: one
# that would pass a deck gets a push from the side, and one with decks only behind it swings round to them, throw by throw,
# at full speed. If a cliff it can clear stands close ahead, the net holds the ball back until it is over the edge. What it
# held it owes, and gives all of it back along the same line, on the next throw if this one was too short. A deck a little
# above the park's own throw gets a stronger one.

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
const REACH_M := 420.0
const CLIFF_STEP_M := 3.0
const CLIFF_REACH_M := 120.0
const CLOSE_M := 45.0
const CLIFF_GAP_M := 6.0
const CLIFF_SLOPE := 0.6
# How much stronger than the park's own number a throw may be, and how far over the edge it aims.
const RISE_MOST := 1.16
const RISE_SPARE_M := 8.0
const PAID_WITHIN := 0.5
# Something else holds a ball that could not be paid in this time.
const PAY_S := 1.0
const SIDE_RAYS := 3
const SIDE_SHARE := 0.25
const OWN_WAY_DOT := 0.7
const OWN_WAY_SPEED := 6.0
const BOUNCE_SPEED := 26.0

var state := IDLE
var facts: Array[String] = []
var _net_y := 0.0
var _up := 0.0
var _out := 0.0
var _gravity := 0.0
var _heights := Callable()
var _stop_accel := 0.0
# This throw's own strength, and the height from which the ball is sent on.
var _rise := 0.0
var _send_above := -INF
var _sent := false
# The ball's line, the least speed it is sent along it, and the most it may do below the edge ahead.
var _own := Vector3.ZERO
var _own_send := 0.0
var _own_limit := INF
var _owed := 0.0
var _pay_left := 0.0
var _side := Vector3.ZERO
var _side_send := 0.0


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
	_owed = 0.0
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
		if velocity.y < _rise - 0.5:
			up = minf(THROW_ACCEL, (_rise - velocity.y) / delta) + _gravity
		else:
			state = SENDING
	_sent = _sent or ball.y >= _send_above
	if not _sent:
		if state == SENDING and velocity.y <= 0.0:
			state = IDLE
			return Vector3.ZERO
		return Vector3.UP * up + _held(delta, velocity)
	if state == SENDING and velocity.y <= 0.0 and _owed <= 0.0:
		state = IDLE
		return Vector3.ZERO
	var along := velocity.dot(_own)
	var push := _own * clampf((_own_send - along) / delta, 0.0, SEND_ACCEL)
	if _owed > 0.0:
		push = _own * clampf((maxf(_owed, _own_send) - along) / delta, 0.0, HOLD_ACCEL)
		_pay_left -= delta
		if along >= _owed - PAID_WITHIN or _pay_left <= 0.0:
			_owed = 0.0
	return Vector3.UP * up + push + _side * clampf((_side_send - velocity.dot(_side)) / delta, 0.0, SEND_ACCEL)


func _held(delta: float, velocity: Vector3) -> Vector3:
	var along := velocity.dot(_own)
	if along <= _own_limit:
		return Vector3.ZERO
	_owed = maxf(_owed, along)
	_pay_left = PAY_S
	return -_own * minf((along - _own_limit) / delta, HOLD_ACCEL)


# Its own way if that meets a deck, else toward the deck ahead, else the nearest one a throw can reach.
func _choose_way(ball: Vector3, velocity: Vector3, facing: Vector3) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var face := Vector3(facing.x, 0.0, facing.z)
	face = face.normalized() if face.length_squared() > 0.0001 else Vector3.FORWARD
	if flat.dot(_own) < 0.0:
		_owed = 0.0
	# A slow ball moving away from the wall it looks at has just come off that wall: it wants to go on, not back.
	var bounced := flat.length() < BOUNCE_SPEED and flat.dot(face) < 0.0 and _wall_ahead(ball, face)
	var has_way := _owed > 0.0 or (flat.length() >= OWN_WAY_SPEED and not bounced)
	if _owed <= 0.0:
		_own = flat.normalized() if has_way else face
	var steps := int(REACH_M / STEP_M)
	var points := PackedVector2Array()
	for r in RAYS:
		var way := _own.rotated(Vector3.UP, TAU * r / RAYS)
		for s in steps:
			var p := ball + way * STEP_M * (s + 1)
			points.append(Vector2(p.x, p.z))
	var ground: Variant = _heights.call(points)
	var most := _up * RISE_MOST
	var top := ball.y - _sink(velocity.y) + most * most * _climb_per_speed() - RIM_CLEAR_M - RISE_SPARE_M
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
	var speed := maxf(flat.dot(_own), _owed)
	_own_send = 0.0
	_own_limit = INF
	_side = Vector3.ZERO
	_side_send = 0.0
	_send_above = -INF
	_sent = false
	_pay_left = PAY_S
	var best := INF
	var pick := -1
	for r in RAYS:
		if high[r] == -INF:
			continue
		# A way with deck on both sides of it leads onto the deck, not along its edge.
		var ahead := _own.dot(_own.rotated(Vector3.UP, TAU * r / RAYS)) >= OWN_WAY_DOT and high[0] != -INF and far[0] <= far[r] + STEP_M
		var cost := far[r] - (REACH_M * SIDE_RAYS if ahead else 0.0)
		for k in range(1, SIDE_RAYS + 1):
			cost += SIDE_SHARE * (far[(r + k) % RAYS] + far[r - k])
		if cost < best:
			best = cost
			pick = r
	var goal := -INF
	if pick >= 0:
		var way := _own.rotated(Vector3.UP, TAU * pick / RAYS)
		var ahead := _own.dot(way)
		goal = high[pick]
		_send_above = goal + RIM_CLEAR_M if far[pick] <= CLOSE_M else -INF
		if not has_way:
			_own = way
			_own_send = _out
		elif ahead >= OWN_WAY_DOT and high[0] > -INF and far[0] <= far[pick] + STEP_M:
			_own_send = _out
		else:
			# Only a push from the side: all the speed it brought stays on its own way.
			_side = way - _own * ahead
			if _side.length_squared() < 0.0001:
				_side = _own.rotated(Vector3.UP, TAU * 0.25 * (1.0 if far[pick - 1] <= far[pick + 1] else -1.0))
			_side = _side.normalized()
			_own_send = _out * maxf(ahead, 0.0)
			_side_send = _out if ahead < OWN_WAY_DOT else minf(_out, maxf(speed, _own_send) * tan(_own.angle_to(way)))
	var cliff := _cliff_ahead(ball, _own)
	var clears: bool = cliff.y > -INF and cliff.y <= top
	_rise = clampf(sqrt(maxf(0.0, (maxf(goal, cliff.y if clears else -INF) + RIM_CLEAR_M + RISE_SPARE_M - ball.y + _sink(velocity.y)) / _climb_per_speed())), _up, most)
	if clears:
		var seconds := _seconds_to(cliff.y + RIM_CLEAR_M, ball.y, velocity.y)
		var gap := maxf(0.0, cliff.x - CLIFF_GAP_M)
		_own_limit = gap / seconds
		if maxf(speed, _own_send) > _own_limit:
			# It also travels while it is being slowed.
			_own_limit = maxf(0.0, gap - speed * speed / (2.0 * HOLD_ACCEL)) / seconds
			_send_above = maxf(_send_above, cliff.y + RIM_CLEAR_M)


# How far off the first cliff on this line stands, and how high its top is.
func _cliff_ahead(ball: Vector3, way: Vector3) -> Vector2:
	var points := PackedVector2Array()
	for s in int(CLIFF_REACH_M / CLIFF_STEP_M):
		var p := ball + way * CLIFF_STEP_M * (s + 1)
		points.append(Vector2(p.x, p.z))
	var ground: Variant = _heights.call(points)
	for i in points.size():
		var h := float(ground[i])
		if h <= _net_y:
			continue
		for k in range(i + 1, points.size()):
			if float(ground[k]) < h + CLIFF_STEP_M * CLIFF_SLOPE:
				break
			h = float(ground[k])
		return Vector2(CLIFF_STEP_M * (i + 1), h)
	return Vector2(INF, -INF)


func _wall_ahead(ball: Vector3, face: Vector3) -> bool:
	return _cliff_ahead(ball, face).x <= CLOSE_M


# How far it still sinks into the net, and how high a throw goes for the square of its speed.
func _sink(fall: float) -> float:
	return fall * fall / (2.0 * _stop_accel) if fall < 0.0 else 0.0


func _climb_per_speed() -> float:
	return 0.5 / THROW_ACCEL + 0.5 / _gravity


# How long a ball caught here takes to come back up past `height`.
func _seconds_to(height: float, y: float, fall: float) -> float:
	var thrown_from := y - _sink(fall) + _rise * _rise / (2.0 * THROW_ACCEL)
	var spare := maxf(0.0, _rise * _rise - 2.0 * _gravity * maxf(0.0, height - thrown_from))
	return absf(minf(fall, 0.0)) / _stop_accel + _rise / THROW_ACCEL + (_rise - sqrt(spare)) / _gravity
