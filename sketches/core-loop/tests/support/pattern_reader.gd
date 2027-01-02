extends RefCounted

# A player made of arithmetic: reads the dangers of a pattern and says which way to steer. It knows no more than an eye
# could, and answers as late as a hand does. So a pattern it cannot pass is one that nobody can be asked to pass.

const Danger := preload("res://src/combat/patterns/danger.gd")

# It acts on what it saw this long ago.
const REACTS_S := 0.25
# So far ahead it looks, and so often it thinks again.
const SEES_S := 2.6
const THINKS_S := 0.1
const STEP_S := 0.1
# The places it weighs up, metres to the side of where it is.
const PLACES := [0.0, -2.0, 2.0, -4.0, 4.0, -6.0, 6.0, -9.0, 9.0, -12.0, 12.0, -16.0, 16.0]
# A hand closes in on a place this briskly, per second, and takes the speed off in time.
const BRISK := 3.0
# More room than this is worth nothing to it.
const ROOM_M := 1.5
# At this speed a full key with the drive held pushes the ball aside by so many m/s each second. Measured on the real ball;
# pattern_bench_test goes red when it has moved.
const PUSH := [Vector2(16.0, 9.8), Vector2(30.0, 18.0), Vector2(45.0, 20.2)]

var _seen: Array = []
var _due := 0.0
# Where it is going, metres along `right` in the world.
var _goal := INF
# The choices still on their way from the eye to the hand: when, which.
var _coming: Array[Vector2] = []


## How hard to steer to the right of `ahead`, -1 to 1. `look` is asked for the dangers only when it thinks.
func steer(now: float, at: Vector3, velocity: Vector3, ahead: Vector3, look: Callable) -> float:
	var right := ahead.cross(Vector3.UP)
	if _goal == INF:
		_goal = at.dot(right)
	if now >= _due:
		_due = now + THINKS_S
		_seen = look.call(SEES_S)
		_coming.append(Vector2(now + REACTS_S, _choose(at, velocity, right)))
	while not _coming.is_empty() and _coming[0].x <= now:
		_goal = _coming.pop_front().y
	return _hand(_goal, at.dot(right), velocity.dot(right), push_at(Vector2(velocity.x, velocity.z).length()))


static func push_at(speed: float) -> float:
	var below: Vector2 = PUSH[0]
	for row: Vector2 in PUSH:
		if speed <= row.x:
			return row.y if row.x == below.x else remap(speed, below.x, row.x, below.y, row.y)
		below = row
	return below.y


static func _hand(goal: float, side: float, side_speed: float, push: float) -> float:
	return clampf(((goal - side) * BRISK * BRISK - 2.0 * BRISK * side_speed) / push, -1.0, 1.0)


func _choose(at: Vector3, velocity: Vector3, right: Vector3) -> float:
	var side := at.dot(right)
	var best := _goal
	var best_worth := _worth(at, velocity, right, _goal) + 0.1
	for off: float in PLACES:
		var worth := _worth(at, velocity, right, side + off)
		if worth > best_worth + 0.001:
			best_worth = worth
			best = side + off
	return best


# Late trouble is better than early trouble, and room is better than none.
func _worth(at: Vector3, velocity: Vector3, right: Vector3, goal: float) -> float:
	var push := push_at(Vector2(velocity.x, velocity.z).length())
	var place := at
	var speed := velocity
	var tightest := ROOM_M
	var clock := 0.0
	while clock < SEES_S:
		# What the hand does now still holds until the new choice reaches it.
		var to := _goal if clock < REACTS_S else goal
		speed += right * _hand(to, place.dot(right), speed.dot(right), push) * push * STEP_S
		var next := place + speed * STEP_S
		for one: Danger in _seen:
			var room := one.room(place, next, clock, STEP_S)
			if room < 0.0:
				return clock - SEES_S - 10.0
			tightest = minf(tightest, room)
		place = next
		clock += STEP_S
	return tightest - absf(goal - at.dot(right)) * 0.01
