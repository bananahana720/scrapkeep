# what somebody can tell about a ball that comes at them: when, how near, which side, how hard
extends SceneTree

const BallSense := preload("res://src/combat/ball_sense.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

# Every answer is compared with a ball that is really rolled on, tick by tick, at 60, 90 and 120 Hz.

const RATES := [60, 90, 120]
const RADIUS := 0.8

# speed, turn (radians a second), the place as seen from a ball that rolls toward -Z: metres ahead, metres to the right
const ROLLS := [
	["straight at it", 20.0, 0.0, 24.0, 0.0],
	["a near miss on its left", 20.0, 0.0, 24.0, 2.6],
	["a near miss on its right", 14.0, 0.0, 20.0, -2.6],
	["a graze", 24.0, 0.0, 30.0, 1.5],
	["curving into it", 16.0, 0.8, 16.0, 7.0],
	["curving away from it", 16.0, -0.8, 18.0, 0.5],
	["a tight circle round it", 14.0, 2.0, 0.0, 7.0],
	["already past", 20.0, 0.0, -6.0, 1.0],
	["too far away to matter", 8.0, 0.0, 60.0, 0.0],
]

var _t := T.new("ball_sense_test")


class Ball:
	var at := Vector3.ZERO
	var v := Vector3.ZERO

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return v


func _initialize() -> void:
	for hz in RATES:
		for roll in ROLLS:
			_against_a_rolled_ball(hz, roll)
		_reads_the_turn(hz)
	_standing()
	_overlapping()
	_overhead()
	_way_out()
	PackPressure.reset_for_tests()
	quit(_t.verdict())


func _against_a_rolled_ball(hz: int, roll: Array) -> void:
	var speed: float = roll[1]
	var turn: float = roll[2]
	var place := Vector3(roll[4], 0.0, -float(roll[3]))
	var v := Vector3.FORWARD * speed
	var guess := BallSense.sense(Vector3.ZERO, v, turn, place, RADIUS)
	var dt := 1.0 / hz
	var reach := RADIUS + Tuning.RADIUS
	var at := Vector3.ZERO
	var best := place.length()
	var best_t := 0.0
	var touch := INF
	var force := 0.0
	for i in int(BallSense.HORIZON_S * hz):
		var heading := v.rotated(Vector3.UP, -turn * (i + 0.5) * dt)
		at += heading * dt
		var d := at.distance_to(place)
		if d < best - 0.0001:
			best = d
			best_t = (i + 1) * dt
		if d <= reach and touch == INF:
			touch = (i + 1) * dt
			force = maxf(0.0, heading.dot((place - at).normalized()))
	var label := "%s, %d Hz" % [roll[0], hz]
	_t.near("%s: how near" % label, guess.gap, best - reach, speed * dt * 0.5)
	_t.near("%s: when" % label, guess.seconds, best_t, 2.0 * dt)
	_t.check("%s: hit or miss" % label, guess.hits() == (touch < INF), "guess %s, truth %s" % [guess.touch, touch])
	if touch < INF and guess.hits():
		_t.near("%s: first touch" % label, guess.touch, touch, 2.0 * dt)
		_t.near("%s: how hard" % label, guess.force, force, speed * 0.2)


# The turn comes from the shared watch on the ball. A held curve must be read as one at every tick rate.
func _reads_the_turn(hz: int) -> void:
	PackPressure.reset_for_tests()
	var ball := Ball.new()
	var dt := 1.0 / hz
	var turn := 0.9
	ball.v = Vector3.FORWARD * 16.0
	for i in 2 * hz:
		ball.v = ball.v.rotated(Vector3.UP, -turn * dt)
		ball.at += ball.v * dt
		PackPressure.observe_tick(ball.v, dt)
	var place := PackPressure.predict(ball, 1.2)
	var guess := BallSense.of(ball, place, RADIUS)
	_t.near("a held curve ends at the place, %d Hz" % hz, guess.gap, -(RADIUS + Tuning.RADIUS), 0.05)
	_t.near("a held curve gets there in time, %d Hz" % hz, guess.seconds, 1.2, 0.02)
	var straight := BallSense.sense(ball.at, ball.v, 0.0, place, RADIUS)
	_t.check("without the turn it would look like a miss, %d Hz" % hz, not straight.hits(), "gap %.2f" % straight.gap)


func _standing() -> void:
	var guess := BallSense.sense(Vector3.ZERO, Vector3.ZERO, 0.0, Vector3(0, 0, -5), RADIUS)
	_t.check("a standing ball does not come", not guess.coming() and not guess.hits() and guess.force == 0.0)
	_t.near("a standing ball is as near as it is", guess.gap, 5.0 - RADIUS - Tuning.RADIUS)


func _overlapping() -> void:
	var guess := BallSense.sense(Vector3.ZERO, Vector3.FORWARD * 10.0, 0.0, Vector3(0, 0, -1.0), RADIUS)
	_t.check("touching already is a hit now", guess.touch == 0.0, "touch %s" % guess.touch)
	_t.near("touching already pushes with the whole speed", guess.force, 10.0, 0.01)


func _overhead() -> void:
	var guess := BallSense.sense(Vector3(0, 9, 0), Vector3(0, -3, -12), 0.0, Vector3(0, 1, -10), RADIUS)
	_t.near("a ball in the air says how high", guess.above, 8.0)
	_t.near("falling is not rolling", guess.seconds, 10.0 / 12.0, 0.001)


func _way_out() -> void:
	for x in [-1.2, 1.2]:
		var place := Vector3(x, 0, -20)
		var guess := BallSense.sense(Vector3.ZERO, Vector3.FORWARD * 20.0, 0.0, place, RADIUS)
		_t.eq("which side, x %.1f" % x, guess.side, int(signf(x)))
		var moved := BallSense.sense(Vector3.ZERO, Vector3.FORWARD * 20.0, 0.0, place + guess.away, RADIUS)
		_t.near("a metre along the way out is a metre more air, x %.1f" % x, moved.gap - guess.gap, 1.0, 0.01)
	var ahead := BallSense.sense(Vector3.ZERO, Vector3.FORWARD * 20.0, 0.0, Vector3(0, 0, -20), RADIUS)
	_t.eq("dead ahead has no side", ahead.side, 0)
	_t.near("dead ahead still names a way out", ahead.away.dot(Vector3.RIGHT), 1.0, 0.001)
