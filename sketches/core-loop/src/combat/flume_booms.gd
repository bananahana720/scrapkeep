extends RefCounted

# The three horns that turn round the pump on their booms. Winding the pump turns them, but slower than the ball goes
# round. The live horn starts ahead of the line the ball would leave along, the line catches up with it while the cap
# opens, and then runs past it. Letting go while the horn is on the line is the player's own moment. By itself the frame
# stands still. All points are measured from the pump's middle.
const Tuning := preload("res://src/movement/tuning.gd")
const COUNT := 3
const REACH := 24.0
const HEIGHT := 3.9
# The bell of a horn as it is drawn: how far behind the middle, and how wide there. What the ball touches is what counts,
# in every round and at every tilt.
const BELL: Array[Vector2] = [Vector2(-2.1, 4.6), Vector2(-1.2, 4.6), Vector2(-0.8, 4.0), Vector2(1.5, 3.4)]
const MOUTH := 4.6
# A ball this near to the bell still touches it. An open mouth takes a ball that is a little farther off.
const GRAZE := 0.2
const GULP := 0.6
# In the second round the horns swing up on their booms: a ball in the air drops in from above. This far out and this
# high stands the middle of the mouth then, and it leans back this far.
const TIPPED_REACH := 23.0
const TIPPED_HEIGHT := 5.5
const LEANS := deg_to_rad(40.0)
# In the last round the horn stands on the very circle the line swings the ball round, near or far. It keeps ahead of the
# ball by the way that takes it this many seconds for as long as the line holds. The moment the player lets go it stops,
# and the ball flies into it. Whoever only holds on never reaches it.
const CLOSE_REACH := Vector2(13.0, 29.0)
const CLOSE_MEET := 0.45
const CLOSE_AHEAD := Vector2(0.3, 1.2)
const CLOSE_SLEW := 16.0
# A ball that has not met the horn this long after it should have was not thrown at it.
const CLOSE_LATE := 0.3
const SLEW := 4.0
const IN_PLACE := 0.12
# The share of the ball's turning the frame keeps up with once the cap is open.
const GEAR := 0.72
# The least the horn loses on the ball in a second, so a slow swing meets it before the line parts.
const MEET := 0.45
# In the air the ball rises and falls on its line, so there the horn holds to the line itself and loses this much on it.
const MEET_TIPPED := 0.6
# It never falls behind the line: a ball swung fast is already outside the ring near the end, and no horn catches up with it.
const LEAST_AHEAD := 0.06
# How far ahead of the line the horn stands when the cap opens.
const AHEAD := 0.38
# A ball let go while the cap stands open is caught: the horn leans over and lifts on its boom to where the ball will cross
# its ring. This far at the most, so quickly at the most, and it gathers way first. Farther off, the throw was not meant for it.
const LEANS_OVER := 0.75
const LIFTS := 16.0
const LEAN_SPEED := 2.6
const LIFT_SPEED := 42.0
const GATHERS := 0.09
# The way back, once the ball is down or the mouth has closed.
const LEAN_BACK := 0.8
const LIFT_BACK := 9.0
# So near to the line the ball still goes in, with room to spare: whoever lets go at the first sign flies in too.
const ON_LINE := 0.14
# Holding forward with the view still turning after the ball bends its way outwards by about this much.
const DRIFT := 0.1
# From this far ahead a horn is met most evenly.
const PREFER := 1.2

var yaw := 0.0
var standing: Array[bool] = [true, true, true]
var live := 0
# 0 with the mouths along the floor, 1 with the mouths tipped up.
var tip := 0.0
# 0 with the horns out on their booms, 1 with the last one drawn in to the circle of the short line.
var close := 0.0
# 1 when the ball goes round with rising yaw, -1 the other way.
var side := 1.0
# How far the live horn has leant over toward a thrown ball, as a yaw, and how far it has lifted.
var lean: float:
	get:
		return _leans[live]
	set(value):
		_leans[live] = value
var lift: float:
	get:
		return _lifts[live]
	set(value):
		_lifts[live] = value
# Each horn swings back by itself, also when another one has become the live one.
var _leans: Array[float] = [0.0, 0.0, 0.0]
var _lifts: Array[float] = [0.0, 0.0, 0.0]
var _leaning := 0.0
var _lifting := 0.0
var _goal := 0.0
var _start := 0.0
var _lead := AHEAD
var _circle := 14.5
# How long the thrown ball still flies until it meets the last horn.
var _meets_in := CLOSE_MEET
var _ball_yaw := 0.0
var mouth_turn := [PI, PI, PI]


static func yaw_of(at: Vector3) -> float:
	return atan2(-at.z, at.x)


func horn_yaw(index: int) -> float:
	return yaw + index * TAU / COUNT + _leans[index]


# How far a horn hangs above its place on the ring.
func lifted(index: int) -> float:
	return _lifts[index]


func reach() -> float:
	return lerpf(lerpf(REACH, TIPPED_REACH, tip), _circle, close)


func horn_point(index: int) -> Vector3:
	return Vector3.RIGHT.rotated(Vector3.UP, horn_yaw(index)) * reach() + Vector3.UP * (lerpf(HEIGHT, TIPPED_HEIGHT, tip) + lifted(index))


func mouth() -> Vector3:
	return horn_point(live)


# Which way the mouth looks, as a yaw. At rest it looks at the pump.
func mouth_yaw(index: int) -> float:
	return horn_yaw(index) + mouth_turn[index]


# The way the mouth points.
func facing(index: int) -> Vector3:
	return (Vector3.RIGHT * cos(LEANS * tip) + Vector3.UP * sin(LEANS * tip)).rotated(Vector3.UP, mouth_yaw(index))


# Where the ball crosses the ring the horns stand on if it leaves the way it moves now.
static func goal(ball: Vector3, motion: Vector3, ring := REACH) -> float:
	var at := Vector2(ball.x, ball.z)
	var way := Vector2(motion.x, motion.z).normalized()
	var along := at.dot(way)
	var out := at + way * (sqrt(maxf(0.0, along * along + ring * ring - at.length_squared())) - along)
	return atan2(-out.y, out.x)


# How far the live horn stands ahead of the line, in radians. Below zero the line has run past it.
func ahead() -> float:
	return angle_difference(_goal, horn_yaw(live)) * side


# Whether the horn stands where the cap may open.
func in_place() -> bool:
	return absf(ahead() - (_lead if close > 0.5 else AHEAD)) <= IN_PLACE


# 0 far from the line, 1 when a ball let go now flies into the middle of the mouth.
func nearness() -> float:
	return clampf(1.0 - absf(ahead()) / (2.0 * ON_LINE), 0.0, 1.0)


# Where the ball meets the horns' ring: let go and flying, or in the last round still on its line.
func _meets(ball: Vector3, motion: Vector3) -> float:
	return yaw_of(ball) if close > 0.5 else goal(ball, motion, reach()) - side * DRIFT * (1.0 - tip)


# A line has begun to turn the pump. The horn that is met most evenly becomes the live one.
func engage(ball: Vector3, motion: Vector3) -> void:
	side = 1.0 if ball.cross(motion).y >= 0.0 else -1.0
	_goal = _meets(ball, motion)
	_ball_yaw = yaw_of(ball)
	var least := INF
	for i in COUNT:
		var gap := wrapf(angle_difference(_goal, horn_yaw(i)) * side - PREFER, -PI, PI)
		if standing[i] and absf(gap) < least:
			least = absf(gap)
			live = i
			_start = PREFER + gap


# `wound` runs from 0 to 1 while the cap is wound open.
func turn(dt: float, ball: Vector3, motion: Vector3, wound: float) -> void:
	_goal = _meets(ball, motion)
	var now := yaw_of(ball)
	var turned := angle_difference(_ball_yaw, now)
	_ball_yaw = now
	if close > 0.5:
		_meets_in = CLOSE_MEET
		# The line still draws the ball in. The horn comes in with it, or the ball would pass inside.
		_circle = move_toward(_circle, clampf(Vector2(ball.x, ball.z).length(), CLOSE_REACH.x, CLOSE_REACH.y), CLOSE_SLEW * dt)
		_lead = clampf(motion.length() / maxf(Vector2(ball.x, ball.z).length(), 1.0) * CLOSE_MEET, CLOSE_AHEAD.x, CLOSE_AHEAD.y)
		turned = clampf(angle_difference(horn_yaw(live), now + side * lerpf(_start, _lead, clampf(wound, 0.0, 1.0))), -SLEW * dt, SLEW * dt)
	elif wound < 1.0:
		_lead = AHEAD
		# A ball still being pulled in points past the pump. Follow the even circle it will settle on, and its real way
		# only as the cap is about to open.
		var circle := now + side * acos(clampf(Vector2(ball.x, ball.z).length() / reach(), 0.3, 0.9))
		var want := lerp_angle(circle, _goal, wound) + side * lerpf(_start, AHEAD, wound)
		turned = clampf(angle_difference(horn_yaw(live), want), -SLEW * dt, SLEW * dt)
	elif tip > 0.5:
		_lead = maxf(LEAST_AHEAD, _lead - MEET_TIPPED * dt)
		turned = clampf(angle_difference(horn_yaw(live), _goal + side * _lead), -SLEW * dt, SLEW * dt)
	else:
		turned = side * (turned * side - maxf(turned * side * (1.0 - GEAR), MEET * dt))
	yaw = wrapf(yaw + turned, -PI, PI)
	_look(ball, dt)


# A ball was let go at the open mouth and is on its way. `falls` is how fast it gains speed downwards. Says whether the horn
# goes for it.
func catch(dt: float, ball: Vector3, motion: Vector3, falls: float) -> bool:
	var at := Vector2(ball.x, ball.z)
	var way := Vector2(motion.x, motion.z)
	if way.length() < 1.0 or at.length() >= reach() + MOUTH:
		return false
	var cross := goal(ball, motion, reach())
	var left := dt
	if close > 0.5:
		# The ball may still have been on its way in when it was let go. The horn draws in or out to its straight way.
		_meets_in -= dt
		if _meets_in < -CLOSE_LATE:
			return false
		left = maxf(_meets_in, dt)
		var meet := at + way * left
		cross = atan2(-meet.y, meet.x)
		_circle = move_toward(_circle, meet.length(), CLOSE_SLEW * dt)
	else:
		var out := Vector2(cos(cross), -sin(cross)) * reach() - at
		left = maxf(out.dot(way.normalized()) / way.length(), dt)
	var aside := lean + angle_difference(horn_yaw(live), cross)
	if absf(aside) > LEANS_OVER:
		return false
	var high := maxf(Tuning.RADIUS, ball.y + motion.y * left - 0.5 * falls * left * left)
	var up := clampf(high - TIPPED_HEIGHT, HEIGHT - TIPPED_HEIGHT, LIFTS) * tip
	_leaning = _gather(_leaning, (aside - lean) / left, LEAN_SPEED, dt)
	_lifting = _gather(_lifting, (up - lift) / left, LIFT_SPEED, dt)
	lean += _leaning * dt
	lift += _lifting * dt
	_look(ball, dt)
	return true


static func _gather(speed: float, want: float, most: float, dt: float) -> float:
	return move_toward(speed, clampf(want, -most, most), most * dt / GATHERS)


# The horn sinks back on its boom, and `aside` also swings back over its foot.
func settle(dt: float, aside := true) -> void:
	_leaning = 0.0
	_lifting = 0.0
	for i in COUNT:
		_lifts[i] = move_toward(_lifts[i], 0.0, LIFT_BACK * dt)
		if aside or i != live:
			_leans[i] = move_toward(_leans[i], 0.0, LEAN_BACK * dt)


func _look(ball: Vector3, dt: float) -> void:
	mouth_turn[live] = rotate_toward(mouth_turn[live], yaw_of(ball - mouth()) - horn_yaw(live), SLEW * dt)


# The standing horn whose closed cap a ball runs into, or -1.
func struck(ball: Vector3, motion: Vector3, least_speed: float) -> int:
	if motion.length() < least_speed:
		return -1
	for i in COUNT:
		if standing[i] and touches(i, ball, GRAZE):
			return i
	return -1


# Whether a ball is in the open mouth, or at its rim.
func within(index: int, ball: Vector3) -> bool:
	return touches(index, ball, GULP)


func touches(index: int, ball: Vector3, spare: float) -> bool:
	var away := ball - horn_point(index)
	var before := facing(index)
	var back := -away.dot(before)
	var room := Tuning.RADIUS + spare
	if back < BELL[0].x - room or back > BELL[-1].x + room:
		return false
	var wide := BELL[-1].y
	for n in BELL.size() - 1:
		if back <= BELL[n + 1].x:
			wide = lerpf(BELL[n].y, BELL[n + 1].y, clampf(inverse_lerp(BELL[n].x, BELL[n + 1].x, back), 0.0, 1.0))
			break
	return (away + before * back).length() <= wide + room


# The standing horn nearest to a point in the drum.
func nearest(to: Vector3) -> int:
	var best := live
	for i in COUNT:
		if standing[i] and horn_point(i).distance_squared_to(to) < horn_point(best).distance_squared_to(to):
			best = i
	return best


# The live horn is gone. The next one that still stands takes its place.
func lose() -> void:
	standing[live] = false
	lean = 0.0
	lift = 0.0
	live = maxi(0, standing.find(true))
