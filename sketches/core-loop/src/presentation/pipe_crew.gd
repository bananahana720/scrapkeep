extends RefCounted

# Three workers on their break, on top of a big pipe that lies beside the road. A ball that rolls by sends them head over
# heels into it, just in time, and out of the end that faces it come three numbers for how it did that. Whoever jumps over
# them, creeps up or comes back is judged too. Hit, the pipe rolls off to the side with them in it.
# It has no body: nothing here ever stops, slows or steers the ball, and the pipe always gets out of its line.

const BallSense := preload("res://src/combat/ball_sense.gd")

const BALL_M := 1.0
const HALF_M := 3.2
const RADIUS_M := 1.05
const GRAVITY := 26.0

# Slower than this nobody is afraid of it.
const SLOW_MPS := 6.0
const SLOW_M := 10.0
# They dive this long before it is beside them, and the numbers are out this long before, so that they can be read.
const DIVE_S := 1.75
const SHOW_S := 1.3
# Whoever rolls by far off loses them at the edge of the picture before they are beside each other, so all of it comes that
# much sooner: the plates reach this far out, the picture is this wide for its depth, and the camera this far behind.
const PLATES_M := 3.3
const WIDE := 1.4
const CAMERA_M := 7.7
# A ball that comes straight at them may still jump: they hold out this long before it is there.
const NERVE_S := 0.37
# Further off than this, from skin to skin, it does not concern them.
const NEAR_M := 7.0
const CLOSE_M := 0.6
const FAST := Vector2(8.0, 26.0)
# Whoever rolls by a little faster than one cruises gets a middling number for that alone, however far off.
const PLAIN_MPS := 16.0
# Whoever gets this high has jumped over it. They are generous: the pipe itself is half a metre higher.
const CLEARS_M := RADIUS_M * 2.0 - 0.5
# The ball has to have been this far away before they judge it again.
const AGAIN_M := 16.0

const IN_S := 0.2
const OUT_S := 0.14
const BACK_S := 0.7
const HOLD_S := 3.2

const TOP := 5
const STRICT_TOP := 3
const HIGH := 4
const MIDDLE := 3
const MIDDLE_WORTH := 1.0 / 3.0

# Rolling off: how far it keeps from the ball's skin, how fast it leaves the line, and how it comes to rest.
const CLEAR_M := 1.4
const LEAVE_MPS := 13.0
const DRAG := 9.0
# Out of the ball's line by this much is enough where there is no more room.
const LEAVE_LEAST_M := 0.3
const TURN_RATE := 9.0
const HOME_MPS := 5.0
const HOME_FROM_M := 26.0

# Somebody else is here whom they would rather look at: this far out of the pipe.
const PEEK_S := 0.5
# Whoever has jumped over them and comes down on the far end of the pipe within this time keeps their numbers.
const LANDS_S := 1.4
# A ball slower than this is not on its way anywhere.
const LEAVES_MPS := 1.0

enum { SIT, IN, OUT, TELL, BACK, ROLL, DIZZY, HOME }

var state := SIT
var t := 0.0
# The middle of the pipe on the ground, the heading of its axis, and how far it has turned over.
var pos := Vector3.ZERO
var yaw := 0.0
var rolled := 0.0
# How far they are in the pipe, and how far the numbers are out, 0 to 1.
var inside := 0.0
var out := 0.0
# Which end the numbers come out of, +1 along the heading.
var end := -1.0
# Their heads out of the pipe, 0 to 1, and whom they look at.
var peek := 0.0
var guest := Vector3.INF
# The ball should be able to read their numbers now: from when it comes within their reach until it is past them.
var showing := false
var marks: Array[int] = [1, 1, 1]
var trick := ""
# How much of their gift the ball has had so far, 0 to 1, and how much of it came with the last "gift".
var given := 0.0
var gift := 0.0
# What happened since the last read: [what, where].
var happened: Array = []

var _floor: Callable
var _home := Vector3.ZERO
var _home_yaw := 0.0
# +1 when the road lies to the right of the heading.
var _road := 1.0
var _near := NEAR_M
var _room := Rect2()
var _armed := true
var _last := ""
var _again := 0
var _seed := 0
# A gift is theirs to give once the ball is past and has not hit them.
var _owed := 0.0
var _leave := 1.0
var _way := Vector3.BACK
var _off := 0.0
var _on := 0.0


# row: "at" its middle, "yaw_deg" the way it lies, "road" the side the ball comes by on, +1 right of that, "near_m" how far
# off it still concerns them, "room" [x, z, width, depth] the clear ground its middle may roll on.
func setup(row: Dictionary, seed_number: int, floor_at: Callable) -> void:
	_seed = seed_number
	_floor = floor_at
	_home_yaw = deg_to_rad(float(row.get("yaw_deg", 0.0)))
	_road = float(row.get("road", 1.0))
	_near = float(row.get("near_m", NEAR_M))
	var room: Array = row["room"]
	_room = Rect2(room[0], room[1], room[2], room[3])
	pos = _on_ground(Vector3(row["at"][0], 0.0, row["at"][1]))
	_home = pos
	yaw = _home_yaw


func along() -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


func road() -> Vector3:
	return along().cross(Vector3.UP) * _road


# How they saw it: two kind ones a point apart, now this one kinder and now that one, and one who finds fault with
# everything and never gives the top one.
static func verdict(points: int, seed_number: int) -> Array[int]:
	var kind := clampi(points, 2, TOP)
	var strict := clampi(kind - 2, 1, STRICT_TOP)
	if posmod(seed_number, 2) == 0:
		return [kind, kind - 1, strict]
	return [kind - 1, kind, strict]


# The highest number they hold up. That one counts.
func best() -> int:
	return marks.max()


# What part of their gift a number is worth. A low one gets applause.
static func worth(mark: int) -> float:
	return 1.0 if mark >= HIGH else MIDDLE_WORTH if mark == MIDDLE else 0.0


# The closer and the faster, the better: 1 to 4. The fifth is for something new.
static func points_for_passing(gap: float, speed: float, near := NEAR_M) -> int:
	var close := clampf(1.0 - (gap - CLOSE_M) / (near - CLOSE_M), 0.0, 1.0)
	var fast := clampf((speed - FAST.x) / (FAST.y - FAST.x), 0.0, 1.0)
	return maxi(1 + roundi(close * lerpf(0.35, 1.0, fast) * 3.0), MIDDLE if speed >= PLAIN_MPS else 1)


# calm: nobody is fighting here. Otherwise they stay in the pipe. other: somebody they look at instead, INF for nobody.
func step(dt: float, ball: Vector3, velocity: Vector3, calm := true, other := Vector3.INF) -> void:
	if dt <= 0.0:
		return
	t += dt
	guest = other
	var looks := calm and guest.is_finite()
	calm = calm and not looks
	peek = move_toward(peek, 1.0 if looks and state == SIT and inside >= 1.0 else 0.0, dt / PEEK_S)
	if looks and state == SIT:
		end = 1.0 if _flat(guest - pos).dot(along()) >= 0.0 else -1.0
	var level := Vector3(velocity.x, 0.0, velocity.z)
	var far := _flat(ball - pos).length()
	_armed = _armed or far > AGAIN_M
	if state != ROLL and _touches(ball):
		_hit(ball, level)
	if _owed > 0.0 and not BallSense.sense(ball, velocity, 0.0, pos, RADIUS_M).coming():
		gift = _owed
		given += _owed
		_owed = 0.0
		happened.append(["gift", _end_at()])
	match state:
		SIT:
			inside = move_toward(inside, 0.0 if calm else 1.0, dt / IN_S)
			if calm and inside <= 0.0 and _armed:
				_watch(ball, velocity, far)
		IN:
			_dive(dt, ball, velocity)
		OUT, TELL:
			out = move_toward(out, 1.0, dt / OUT_S)
			if state == OUT and trick != "jump" and _is_over(ball):
				_judge("jump", 4)
			if t > HOLD_S or not calm:
				_turn_to(BACK)
		BACK:
			out = move_toward(out, 0.0, dt / OUT_S)
			if out <= 0.0:
				inside = move_toward(inside, 0.0 if calm else 1.0, dt / BACK_S)
			if out <= 0.0 and (inside <= 0.0 or not calm):
				_turn_to(SIT)
		ROLL:
			_roll(dt, ball, level)
		DIZZY:
			out = move_toward(out, 1.0 if t < HOLD_S and calm else 0.0, dt / OUT_S)
			if t > HOLD_S + 0.5 and far > HOME_FROM_M:
				_turn_to(HOME)
		HOME:
			_go_home(dt, far)
	showing = calm and _is_read(ball, velocity, level)


# Already before they dive: whatever starts to cover the picture then still covers it when the numbers are out.
func _is_read(ball: Vector3, velocity: Vector3, level: Vector3) -> bool:
	if level.length() > LEAVES_MPS and _flat(pos - ball).dot(level) <= 0.0:
		return false
	match state:
		IN, OUT, TELL, ROLL:
			return true
		DIZZY:
			return t < HOLD_S
		SIT:
			if not _armed or level.length() < SLOW_MPS:
				return false
			var passing := BallSense.sense(ball, velocity, 0.0, pos, RADIUS_M)
			return passing.coming() and passing.seconds < BallSense.HORIZON_S and passing.gap <= _near
		BACK, HOME:
			pass
	return false


func _turn_to(next: int) -> void:
	state = next
	t = 0.0


func _watch(ball: Vector3, velocity: Vector3, far: float) -> void:
	var level := _flat(velocity)
	if level.length() < SLOW_MPS:
		if far < SLOW_M:
			_judge("slow", 1)
			_turn_to(TELL)
		return
	var passing := BallSense.sense(ball, velocity, 0.0, pos, RADIUS_M)
	# Beyond the horizon it is not known yet how near it will come.
	if not passing.coming() or passing.seconds >= BallSense.HORIZON_S or passing.seconds > DIVE_S + _sooner(passing.gap, level.length()) or passing.gap > _near:
		return
	end = -1.0 if level.dot(along()) >= 0.0 else 1.0
	if passing.hits():
		# Its ends lie further out than its middle.
		var longer := absf(level.normalized().dot(along())) * (HALF_M - RADIUS_M) / level.length()
		if passing.touch - longer > NERVE_S:
			return
		if _will_clear(ball, velocity, passing.touch - longer) and _will_clear(ball, velocity, passing.touch + 2.0 * (RADIUS_M + BALL_M) / level.length() + longer):
			_judge("jump", 4)
			_turn_to(TELL)
			return
	happened.append(["dive", pos])
	_turn_to(IN)


func _dive(dt: float, ball: Vector3, velocity: Vector3) -> void:
	inside = move_toward(inside, 1.0, dt / IN_S)
	if _is_over(ball):
		_judge("jump", 4)
		_turn_to(OUT)
		return
	var passing := BallSense.sense(ball, velocity, 0.0, pos, RADIUS_M)
	var pace := _flat(velocity).length()
	if inside < 1.0 or passing.hits() or (passing.coming() and passing.seconds > SHOW_S + _sooner(passing.gap, maxf(pace, SLOW_MPS)) and t < DIVE_S):
		return
	_judge("pass", points_for_passing(maxf(passing.gap, 0.0), pace, _near))
	_turn_to(OUT)


# The same trick again is worth less each time, another one more. Creeping up is no trick.
func _judge(what: String, points: int) -> void:
	_again = _again + 1 if what == _last else 0
	if _again > 0:
		points -= _again
	elif _last != "" and what != "slow":
		points += 1
	_last = what
	trick = what
	_armed = false
	_seed += 1
	marks = verdict(points, _seed)
	out = 0.0
	happened.append(["numbers", _end_at()])
	_owed = maxf(worth(best()) - given, 0.0)


static func _sooner(gap: float, speed: float) -> float:
	return maxf((gap + RADIUS_M + BALL_M + PLATES_M) / WIDE - CAMERA_M, 0.0) / speed


func _will_clear(ball: Vector3, velocity: Vector3, seconds: float) -> bool:
	var height := ball.y + velocity.y * seconds - GRAVITY * 0.5 * seconds * seconds
	return height - BALL_M > pos.y + CLEARS_M


func _is_over(ball: Vector3) -> bool:
	return _beside(ball).length() < RADIUS_M + BALL_M and ball.y - BALL_M > pos.y + CLEARS_M


func _touches(ball: Vector3) -> bool:
	return _beside(ball).length() < RADIUS_M + BALL_M and ball.y - BALL_M <= pos.y + CLEARS_M


# From the nearest point of the axis to the ball.
func _beside(ball: Vector3) -> Vector3:
	var from := _flat(ball - pos)
	return from - along() * clampf(from.dot(along()), -HALF_M, HALF_M)


# The lowest numbers for this, upside down at first, and never anything to pick up.
func _hit(ball: Vector3, level: Vector3) -> void:
	_way = level.normalized() if level.length() > 0.5 else -_beside(ball).normalized()
	_leave = _way_off(_flat(pos - ball).dot(_right(_way)))
	_off = LEAVE_MPS
	_on = level.length() + 2.0
	_armed = false
	if trick != "jump" or state not in [OUT, TELL] or t > LANDS_S:
		inside = 1.0
		out = 0.0
		trick = "ram"
		_owed = 0.0
		_last = "ram"
		_again = 0
		marks = [2, 1, 1]
		happened.append(["rammed", pos])
	_turn_to(ROLL)


# Off to the side with room, away from the road if it can be, else the way the ball has hit it.
func _way_off(off: float) -> float:
	var best := 1.0
	var most := -INF
	for side: float in [-1.0, 1.0]:
		var aside := _right(_way) * side
		var there := pos + aside * maxf(BALL_M + RADIUS_M + LEAVE_LEAST_M - off * side, 0.0)
		var good := (4.0 if _room.has_point(Vector2(there.x, there.z)) else 0.0) - 2.0 * aside.dot(road()) + (0.5 if off * side > 0.0 else 0.0)
		if good > most:
			most = good
			best = side
	return best


# It swings round until it lies along the ball's line, keeps in front of the ball until it is out of that line, and rolls on.
func _roll(dt: float, ball: Vector3, level: Vector3) -> void:
	inside = move_toward(inside, 1.0, dt / IN_S)
	if level.length() > 2.0:
		_way = level.normalized()
	var straight := atan2(_way.x, _way.z)
	if absf(angle_difference(yaw, straight)) > PI * 0.5:
		straight += PI
	yaw = lerp_angle(yaw, straight, 1.0 - exp(-TURN_RATE * dt))
	var aside := _right(_way) * _leave
	var from := _flat(pos - ball)
	var wide := absf(along().dot(aside)) * HALF_M + RADIUS_M
	var gap := from.dot(aside) - wide - BALL_M
	var clear := gap > CLEAR_M or gap > 0.0 and _kept(pos + aside * 0.05).distance_to(pos) < 0.01
	if clear:
		_off = move_toward(_off, 0.0, DRAG * dt)
		_on = move_toward(_on, 0.0, DRAG * 3.0 * dt)
	else:
		_off = LEAVE_MPS
		_on = level.length() + 2.0 if from.dot(_way) > -HALF_M else move_toward(_on, 0.0, DRAG * 3.0 * dt)
	var next := pos + (aside * _off + _way * _on) * dt
	var inside_room := _kept(next)
	if inside_room.distance_to(next) > 0.001 and clear:
		_off = 0.0
		_on = 0.0
	else:
		pos = _on_ground(inside_room)
		rolled += _off * dt / RADIUS_M * (1.0 if aside.dot(along().cross(Vector3.UP)) > 0.0 else -1.0)
	if _off <= 0.2 and _on <= 0.2:
		if trick == "ram":
			end = 1.0 if _flat(ball - pos).dot(along()) >= 0.0 else -1.0
			happened.append(["dizzy", _end_at()])
		_turn_to(DIZZY)


func _kept(at: Vector3) -> Vector3:
	return Vector3(clampf(at.x, _room.position.x, _room.end.x), at.y, clampf(at.z, _room.position.y, _room.end.y))


func _go_home(dt: float, far: float) -> void:
	# A ball that comes back finds them where they are.
	if far < AGAIN_M:
		return
	var left := _flat(_home - pos)
	yaw = lerp_angle(yaw, _home_yaw if absf(angle_difference(yaw, _home_yaw)) < PI * 0.5 else _home_yaw + PI, 1.0 - exp(-2.0 * dt))
	var stride := minf(HOME_MPS * dt, left.length())
	pos = _on_ground(pos + left.normalized() * stride)
	rolled += stride / RADIUS_M * signf(left.dot(along().cross(Vector3.UP)))
	if left.length() < 0.05 and absf(sin(yaw - _home_yaw)) < 0.02:
		pos = _home
		yaw = _home_yaw
		rolled = 0.0
		_turn_to(BACK)


func _end_at() -> Vector3:
	return pos + along() * end * HALF_M + Vector3.UP * RADIUS_M


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, float(_floor.call(at.x, at.z)), at.z)


static func _right(way: Vector3) -> Vector3:
	return way.cross(Vector3.UP)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
