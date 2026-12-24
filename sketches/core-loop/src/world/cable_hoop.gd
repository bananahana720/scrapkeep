extends RefCounted

# When a cable takes the ball: only if the ball wants it. It goes through the hoop from behind, about the way the cable runs,
# or it stands in the hoop and is steered along the cable. A ball that rolls past, across or against the cable is left alone.
# The hoop stands upright at the cable's start and faces along its level direction. Hooks are not asked here.

const Tuning := preload("res://src/movement/tuning.gd")

# The cosine of 60 degrees.
const ALONG := 0.5
# A ball this far from where it was a tick ago was set down there by something else.
const MOVED_M := 4.0
const STANDS_MPS := 6.0
const STICK_LEAST := 0.1


# From one tick's place to the next, so that a fast ball cannot jump over the hoop.
static func goes_through(was: Vector3, now: Vector3, from: Vector3, to: Vector3, radius: float) -> bool:
	var way := _level(from, to)
	var behind := (was - from).dot(way)
	var beyond := (now - from).dot(way)
	var step := now - was
	if behind >= 0.0 or beyond < 0.0 or step.length() > MOVED_M or step.normalized().dot(way) < ALONG:
		return false
	return was.lerp(now, behind / (behind - beyond)).distance_to(from) <= radius


# A ball that starts in the hoop, after a rescue for one, has no way through it.
static func stands_in(ball: Vector3, velocity: Vector3, held: Vector3, from: Vector3, to: Vector3, radius: float) -> bool:
	var off := ball - from
	return absf(off.dot(_level(from, to))) <= Tuning.RADIUS and off.length() <= radius and velocity.length() < STANDS_MPS and steers_along(held, from, to)


static func steers_along(held: Vector3, from: Vector3, to: Vector3) -> bool:
	return held.length() > STICK_LEAST and held.normalized().dot(_level(from, to)) >= ALONG


static func _level(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
