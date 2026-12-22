extends RefCounted

# What somebody at a place can tell about the ball: when it comes by, how near, on which side, how hard.
# Pure functions. The ball is taken to keep its speed and its turn, the same guess as PackPressure.predict.

const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const HORIZON_S := PackPressure.MAX_LEAD_S
const STILL := 0.5
const DEAD_CENTRE := 0.05


class Pass:
	# Seconds until the ball is nearest. 0 when it is nearest now: standing, or already going away.
	var seconds := 0.0
	# Metres of air between the ball's skin and the place's edge at that moment. Below 0 it hits.
	var gap := INF
	# +1 when the place lies to the right of the ball's line, -1 to the left, 0 dead ahead.
	var side := 0
	# The flat way out of the ball's line, one metre long. Dead ahead it points to the ball's right.
	var away := Vector3.ZERO
	# Seconds until skin meets edge, INF when it goes by. 0 when they touch already.
	var touch := INF
	# How hard it would hit: the share of the ball's speed that goes into the place, in m/s.
	var force := 0.0
	# How far the ball's middle is above the place now. A ball in the air may pass over a head.
	var above := 0.0

	func hits() -> bool:
		return touch < INF

	func coming() -> bool:
		return seconds > 0.0


static func of(target, place: Vector3, radius: float) -> Pass:
	return sense(target.ball_position(), target.planar_velocity(), PackPressure.turn_rate(), place, radius)


static func sense(at: Vector3, v: Vector3, turn: float, place: Vector3, radius: float, horizon := HORIZON_S) -> Pass:
	var found := Pass.new()
	found.above = at.y - place.y
	var flat_v := Vector3(v.x, 0.0, v.z)
	var reach := radius + Tuning.RADIUS
	var now := _flat(place - at)
	var speed := flat_v.length()
	if speed < STILL:
		found.gap = now.length() - reach
		found.away = now.normalized()
		found.touch = 0.0 if found.gap <= 0.0 else INF
		return found
	var turning := absf(turn) >= PackPressure.STRAIGHT_TURN
	var nearest := _nearest_on_arc(flat_v, turn, now) if turning else now.dot(flat_v) / (speed * speed)
	var t := clampf(nearest, 0.0, horizon)
	var off := _flat(place - PackPressure.carry(at, flat_v, turn, t))
	if off.length() > now.length() - 0.001:
		t = 0.0
		off = now
	found.seconds = t
	found.gap = off.length() - reach
	var right := _heading(flat_v, turn, t).cross(Vector3.UP)
	var beside := off.dot(right)
	found.side = 0 if absf(beside) < DEAD_CENTRE else int(signf(beside))
	found.away = right * (-1.0 if found.side < 0 else 1.0)
	if now.length() <= reach:
		found.touch = 0.0
	else:
		var before := _arc_before(speed / turn, flat_v, turn, now, reach) if turning else _line_before(now, flat_v, reach)
		var touch := nearest - before
		if turning and touch < 0.0:
			touch += TAU / absf(turn)
		if touch >= 0.0 and touch <= horizon:
			found.touch = touch
	if found.hits():
		var to_place := _flat(place - PackPressure.carry(at, flat_v, turn, found.touch))
		found.force = maxf(0.0, speed * _heading(flat_v, turn, found.touch).dot(to_place.normalized()))
	return found


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func _heading(v: Vector3, turn: float, t: float) -> Vector3:
	return (v if absf(turn) < PackPressure.STRAIGHT_TURN else v.rotated(Vector3.UP, -turn * t)).normalized()


# From the ball to the middle of the circle it rolls on.
static func _to_middle(v: Vector3, turn: float) -> Vector3:
	return Vector3(-v.z, 0.0, v.x) / turn


static func _nearest_on_arc(v: Vector3, turn: float, to_place: Vector3) -> float:
	var out := to_place - _to_middle(v, turn)
	if out.length_squared() < 0.0001:
		return 0.0
	var phi := atan2(out.dot(v) * signf(turn), -out.dot(Vector3(-v.z, 0.0, v.x)) * signf(turn))
	var t := phi / turn
	return t if t >= 0.0 else t + TAU / absf(turn)


# Seconds between first touch and nearest, INF when the line stays clear.
static func _line_before(to_place: Vector3, v: Vector3, reach: float) -> float:
	var speed := v.length()
	var beside := absf(to_place.cross(v).y) / speed
	return INF if beside >= reach else sqrt(reach * reach - beside * beside) / speed


static func _arc_before(circle: float, v: Vector3, turn: float, to_place: Vector3, reach: float) -> float:
	var ring := absf(circle)
	var out := (to_place - _to_middle(v, turn)).length()
	if out < 0.01:
		return INF
	var c := (out * out + ring * ring - reach * reach) / (2.0 * out * ring)
	return INF if c >= 1.0 else acos(maxf(c, -1.0)) / absf(turn)
