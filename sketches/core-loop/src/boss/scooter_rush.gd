extends RefCounted

# Waiting is no answer to the scooter either. When the ball has been slow for a while the admiral
# rides to an open line, stops, shows the lane his ship used to show, and cuts straight across the bowl to the far bank.
# The lane is one chord of the bowl and ends on his ring. Where a ramp or a mast cuts it short he
# pulls up in front of it and drives back the way he came, slower and easy to catch.
const Rules := preload("res://src/boss/boss_rules.gd")
const Tuning := preload("res://src/movement/tuning.gd")
enum { RIDE, AIM, RUN, BACK }

var mark
var heading := Vector3.FORWARD
var _state := RIDE
var _slow := 0.0
var _from := Vector3.ZERO
var _length := 0.0
var _travelled := 0.0
var _answered := false
var _returns := false
var _spot := NAN
var _sought := 0


func aiming() -> bool:
	return _state == AIM


func running() -> bool:
	return _state == RUN


# Off his ring: he stands on the lane, runs it or drives back.
func away() -> bool:
	return _state in [AIM, RUN, BACK]


func speed() -> float:
	return Rules.RUSH_SPEED if _state == RUN else (-Rules.RUSH_BACK if _state == BACK else 0.0)


# Seconds the ball has been slow. One quick roll starts the count again.
func watch(delta: float, speed: float) -> void:
	_slow = _slow + delta if speed < Rules.RUSH_SLOW else 0.0
	if _slow == 0.0:
		look_again()


func impatient() -> bool:
	return _state == RIDE and _slow >= Rules.RUSH_AFTER


# The nearest place on the ring with an open lane to the ball, looked for one step a tick to either
# side. NAN while there is none.
func spot(arena, angle: float, ball: Vector3, free: Callable) -> float:
	if not is_nan(_spot) or not impatient():
		return _spot
	_sought = _sought % 30 + 1
	for side: float in [1.0, -1.0]:
		var there := angle + side * _sought * TAU / 60.0
		if not chord(arena, arena.point_at(there, Rules.SCOOTER_RING, 0.7), ball, free).is_empty():
			_spot = there
			break
	return _spot


# He hurries there and rolls to a stop on it.
static func approach(left: float) -> float:
	return minf(Rules.RUSH_SEEK, sqrt(2.0 * Rules.RUSH_BRAKE * absf(left)) + 1.0)


func look_again() -> void:
	_spot = NAN
	_sought = 0


# The chord through the ball, or nothing where it is too short to be fair or something solid stands
# before him or right behind the ball. `free` measures how far a heading is open.
static func chord(arena, from: Vector3, ball: Vector3, free: Callable) -> Dictionary:
	var flat: Vector3 = (from - arena.global_position).slide(Vector3.UP)
	var toward := (ball - from).slide(Vector3.UP)
	if toward.length() < Rules.RUSH_MIN_LANE:
		return {}
	var way := toward.normalized()
	var b: float = flat.dot(way)
	var c: float = flat.length_squared() - Rules.RUSH_END_R * Rules.RUSH_END_R
	var whole := -b + sqrt(maxf(0.0, b * b - c))
	var open: float = free.call(from, way, whole)
	if open >= whole:
		return {"heading": way, "length": whole, "returns": false}
	if open < toward.length() + Rules.RUSH_PAST:
		return {}
	return {"heading": way, "length": open - 1.0, "returns": true}


func aim(hazard, from: Vector3, lane: Dictionary) -> void:
	mark = hazard
	heading = lane.heading
	_length = lane.length
	_from = from
	_travelled = 0.0
	_answered = false
	_returns = lane.returns
	_state = AIM


func redraw(lane: Dictionary) -> void:
	heading = lane.heading
	_length = lane.length
	_returns = lane.returns


# Where he is after this step. The lane goes with him: only ground still ahead is hot.
func advance(delta: float) -> Vector3:
	if _state == AIM and (not is_instance_valid(mark) or mark.is_live()):
		_state = RUN
	if _state == RUN:
		_travelled = minf(_length, _travelled + Rules.RUSH_SPEED * delta)
		if is_instance_valid(mark):
			mark.lane_front = _travelled + Rules.RUSH_REACH
		if _travelled >= _length and _returns:
			if is_instance_valid(mark):
				mark.finish()
			_state = BACK
	elif _state == BACK:
		_travelled = maxf(0.0, _travelled - Rules.RUSH_BACK * delta)
	return _from + heading * _travelled


func arrived() -> bool:
	return (_state == RUN and _travelled >= _length) or (_state == BACK and _travelled <= 0.0)


# The bumper meets the ball this step.
func meets(ball: Vector3) -> bool:
	if _state != RUN or _answered or not is_instance_valid(mark) or not mark.contains(ball):
		return false
	var along: float = mark.lane_along(ball) - _travelled
	return along > -Rules.RUSH_REACH and along <= Rules.RUSH_REACH


# Who rams whom: a ball that drives into him takes him, one that waits or crosses is hit.
static func rammed_by(velocity: Vector3, ball: Vector3, at: Vector3) -> bool:
	return velocity.dot((at - ball).slide(Vector3.UP).normalized()) >= Rules.RUSH_RAM


func answer() -> void:
	_answered = true


func stop() -> void:
	if is_instance_valid(mark):
		mark.finish()
	mark = null
	_state = RIDE
	_slow = 0.0
	look_again()
