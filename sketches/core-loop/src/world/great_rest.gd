extends RefCounted
# An updraft with a clock: QUIET_S of nothing, BREATH_S of a light pull, then it throws a ball within REACH_M up through a
# round opening HOLE_UP_M above the ground, clear of the stone that stands under it. It never stops a ball, and starts again
# for one that was out of reach.

const Tuning := preload("res://src/movement/tuning.gd")

signal daylight
signal drew_breath
# The speed whoever owns the ball gives it.
signal thrown(velocity: Vector3)
# The ball is through the opening.
signal gone_up

enum { WAITING, QUIET, BREATH, RISING, GONE }

const QUIET_S := 8.0
const BREATH_S := 1.8
# With nobody near it breathes again after this long.
const AGAIN_S := 4.0
const REACH_M := 26.0
const FEEL_M := 45.0
const PULL := 5.0
# The hole, above the ground under it, and how wide it is from its middle.
const HOLE_UP_M := 50.0
const HOLE_M := 5.0
# It starts gently, then the air carries them: always as fast as it takes to come this far past the hole.
const UP := 14.0
const PAST_M := 3.0
const LIFT := 6.0
const LIFT_MOST := 110.0
# There is room to go up this far from the middle of the stone, and above this height there is no stone any more.
const RING_M := 11.0
const EASE_M := 3.0
const OVER_M := 18.0
# From under the round of the stone it also starts outwards, by this much for every metre, up to so much.
const CLEAR := 9.0
const CLEAR_MOST := 20.0
# On the way up the air draws towards the middle, and dies down there instead of swinging.
const DRAW := 14.0
const CALM := 7.5
const DRAW_MOST := 70.0
# Whoever has not come through by now fell past it, and the next breath takes them.
const RISE_MOST_S := 3.0
# Clock sums fall a hair short of round seconds.
const SLACK_S := 0.0001

var state := WAITING
# What pulls the ball down here. Whoever sets this up gives the ball's own.
var gravity: float = Tuning.new().f("gravity")
var _clock := 0.0
var _hole := Vector3.ZERO


# `under` is the point on the ground right under the hole.
func begin(under: Vector3) -> void:
	_hole = under
	_clock = 0.0
	state = QUIET
	daylight.emit()


func reset() -> void:
	state = WAITING


# `at` and `speed` are the ball's. Gives the pull of the air on it, for add_external_accel, or none.
func step(delta: float, at: Vector3, speed: Vector3) -> Vector3:
	if state == GONE:
		return Vector3.UP * gravity
	if state == WAITING:
		return Vector3.ZERO
	_clock += delta
	var to := Vector3(_hole.x - at.x, 0.0, _hole.z - at.z)
	match state:
		QUIET:
			if _clock >= QUIET_S - SLACK_S:
				_breathe()
		BREATH:
			return _step_breath(to)
		RISING:
			return _step_rise(at, speed)
		WAITING, GONE:
			pass
	return Vector3.ZERO


# It draws everyone to the ring round the stone where there is room, from both sides.
func _step_breath(to: Vector3) -> Vector3:
	var off := to.length() - RING_M
	if _clock < BREATH_S - SLACK_S:
		return to.normalized() * PULL * clampf(off / EASE_M, -1.0, 1.0) * smoothstep(0.0, BREATH_S, _clock) if to.length() < FEEL_M else Vector3.ZERO
	if to.length() <= REACH_M:
		state = RISING
		_clock = 0.0
		thrown.emit(to.normalized() * clampf(off * CLEAR, -CLEAR_MOST, 0.0) + Vector3.UP * UP)
	elif _clock >= BREATH_S + AGAIN_S - SLACK_S:
		_breathe()
	return Vector3.ZERO


func _step_rise(at: Vector3, speed: Vector3) -> Vector3:
	if through(at):
		state = GONE
		gone_up.emit()
		return Vector3.ZERO
	if _clock > RISE_MOST_S:
		_breathe()
		return Vector3.ZERO
	return rise(at, speed)


func through(at: Vector3) -> bool:
	return at.y - _hole.y >= HOLE_UP_M


# What the rising air does to a ball at `at` going at `speed`: past the stone first, then in under the hole.
func rise(at: Vector3, speed: Vector3) -> Vector3:
	var to := Vector3(_hole.x - at.x, 0.0, _hole.z - at.z)
	var up := at.y - _hole.y
	var want := to if up > OVER_M else to.normalized() * (to.length() - RING_M)
	var need := sqrt(maxf(0.0, 2.0 * gravity * (HOLE_UP_M + PAST_M - up)))
	var drift := Vector3(speed.x, 0.0, speed.z)
	return (want * DRAW - drift * CALM).limit_length(DRAW_MOST) + Vector3.UP * clampf((need - speed.y) * LIFT, 0.0, LIFT_MOST)


func _breathe() -> void:
	state = BREATH
	_clock = 0.0
	drew_breath.emit()
