extends RefCounted

# When a cable takes the ball: only if the ball wants it. It goes through the hoop from behind, about the way the cable runs. That
# way is asked on the level: a ball that drops off a ledge and falls through the hoop goes through it all the same.
# Or it stands in the hoop and is steered along the cable, or was set down there on that way. A ball that rolls past, across or against the cable is left alone.
# The hoop stands upright at the cable's start and faces along its level direction. Hooks are not asked here.

const BallStep := preload("res://src/movement/ball_step.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# The cosine of 60 degrees.
const ALONG := 0.5
# A ball this far from where it was a tick ago was set down there by something else.
const MOVED_M := 4.0
const STANDS_MPS := 6.0
const STICK_LEAST := 0.1
# From here on a ball that heads for the hoop, but not along the cable, is shown the way in.
const SHOWS_M := 50.0
const HEADS_FOR := 0.85


# From one tick's place to the next, so that a fast ball cannot jump over the hoop.
static func goes_through(was: Vector3, now: Vector3, from: Vector3, to: Vector3, radius: float) -> bool:
	var way := _level(from, to)
	var behind := (was - from).dot(way)
	var beyond := (now - from).dot(way)
	if behind >= 0.0 or beyond < 0.0 or not BallStep.rolled(was, now, MOVED_M) or _level(was, now).dot(way) < ALONG:
		return false
	return was.lerp(now, behind / (behind - beyond)).distance_to(from) <= radius


# A ball that starts in the hoop, after a rescue for one, has no way through it.
static func starts_in(was: Vector3, ball: Vector3, velocity: Vector3, held: Vector3, from: Vector3, to: Vector3, radius: float) -> bool:
	var off := ball - from
	if absf(off.dot(_level(from, to))) > Tuning.RADIUS or off.length() > radius:
		return false
	if velocity.length() < STANDS_MPS:
		return steers_along(held, from, to)
	return was.distance_to(ball) > MOVED_M and _level(Vector3.ZERO, velocity).dot(_level(from, to)) >= ALONG


static func steers_along(held: Vector3, from: Vector3, to: Vector3) -> bool:
	return held.length() > STICK_LEAST and held.normalized().dot(_level(from, to)) >= ALONG


# It heads for the hoop, and as it goes now the cable will leave it alone.
static func comes_wrong(ball: Vector3, velocity: Vector3, from: Vector3, to: Vector3) -> bool:
	if velocity.length() < STANDS_MPS or ball.distance_to(from) > SHOWS_M:
		return false
	var heads := _level(Vector3.ZERO, velocity)
	# A cable straight up or down takes a ball from every side.
	if _level(from, to) == Vector3.ZERO:
		return false
	return heads.dot(_level(ball, from)) > HEADS_FOR and heads.dot(_level(from, to)) < ALONG


static func _level(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
