extends Node3D
# A stone ball as big as a house on its round (great_path.gd). One side has worn flat, so it dips and knocks twice each
# time it comes over that side. What it means for whoever is near: it throws you off its way, it can be leant on when it
# is slow, and the air beside and behind it carries you along.

const GreatPath := preload("res://src/world/great_path.gd")
const GreatBody := preload("res://src/world/great_body.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# "long" when the flat side comes down, "short" when it comes off it again.
signal knocked(kind: String, at: Vector3)
# The ball was in its way and `lands` let the blow count. Whoever owns the ball applies the throw.
signal struck(velocity: Vector3)

const RADIUS := GreatBody.RADIUS
const FLAT_M := 1.0
const TURN_M := TAU * RADIUS
# Half the angle the flat side takes up: acos(1 - FLAT_M / RADIUS).
const FLAT_HALF := 0.50536
# Two knocks nearer than this are heard as one.
const KNOCK_GAP_S := 0.28
# Slower than this it only pushes.
const THROW_FROM := 7.0
const THROW_AHEAD_S := 0.08
const THROW_REST_S := 0.9
const THROW_SIDE := 17.0
const THROW_UP := 15.0
# From beside it to far behind it, measured from its middle.
const WAKE_NEAR := -4.0
const WAKE_FAR := 56.0
const WAKE_WIDE := 16.0
const WAKE_GRIP := 1.4
const WAKE_MOST := 30.0
# Behind it you come up on it, by this much a second from WAKE_GAIN_M behind its back, and end beside it.
const WAKE_GAIN := 5.0
const WAKE_GAIN_M := 14.0
# Well behind it the air also closes in, so the wake goes round a bend with you in it. Any steering beats it.
const WAKE_CLOSE_FROM := 18.0
const WAKE_CLOSE := 0.9
const WAKE_CLOSE_MOST := 9.0

var path := GreatPath.new()
var clock := 0.0
# How fast its clock runs, 1 for the speeds of its way.
var pace := 1.0
# Asked before it throws anybody. A blow that does not count throws nobody.
var lands := func() -> bool: return true
var ball
var now := {}
var in_wake := false
var _body: GreatBody
var _gone := 0.0
var _short_in := -1.0
var _rest := 0.0


func setup(ball_ref, rows: Array, start_s := 0.0) -> void:
	ball = ball_ref
	path.setup(rows)
	clock = start_s
	now = path.where(clock)
	_gone = now.gone
	_body = GreatBody.new()
	add_child(_body)
	_place()


func body() -> GreatBody:
	return _body


func centre() -> Vector3:
	return _body.global_position


# How far it is turned past the middle of its flat side, -PI to PI.
static func turned(gone: float) -> float:
	return wrapf(gone / RADIUS, -PI, PI)


# Its middle above the ground: a ball that tips over the two edges of a flat side.
static func height(turn: float) -> float:
	return RADIUS if absf(turn) >= FLAT_HALF else RADIUS * cos(FLAT_HALF - absf(turn))


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	clock += delta * pace
	now = path.where(clock)
	now.speed *= pace
	_place()
	_step_knock(delta)
	_step_ball(delta)
	_body.step_line(ball)


func _place() -> void:
	var turn := turned(now.gone)
	_body.carry(to_global(now.at + Vector3.UP * height(turn)), global_basis * now.way, now.speed, turn)


func _step_knock(delta: float) -> void:
	if floorf(now.gone / TURN_M) > floorf(_gone / TURN_M):
		knocked.emit("long", centre())
		_short_in = maxf(KNOCK_GAP_S, FLAT_HALF * RADIUS / maxf(now.speed, 0.1))
	_gone = now.gone
	if _short_in > 0.0:
		_short_in -= delta
		if _short_in <= 0.0:
			knocked.emit("short", centre())


func _step_ball(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	in_wake = false
	var way: Vector3 = global_basis * now.way
	var off: Vector3 = ball.ball_position() - centre()
	var velocity: Vector3 = ball.state.velocity
	var closing: float = (way * now.speed - velocity).dot(off.normalized())
	# A line holds you beside it and behind it. In front it lets go, and you are thrown clear like anybody else.
	var held: bool = _body.holds(ball)
	if closing > THROW_FROM and (not held or _body.in_front(ball.ball_position())) and _rest <= 0.0 and off.length() < RADIUS + Tuning.RADIUS + 0.2 + closing * THROW_AHEAD_S and lands.call():
		_rest = THROW_REST_S
		if held:
			ball.release_grapple()
		struck.emit(keep_going(throw_off(way, now.speed, off), velocity, off))
		return
	var behind := -off.dot(way)
	# The air follows the way the ball has rolled, round the bends.
	var then := path.where(maxf(0.0, clock - behind * pace / maxf(now.speed, 1.0)))
	var pull := wake(global_basis * then.way, now.speed, velocity, behind, ball.ball_position() - to_global(then.at))
	in_wake = pull.is_finite()
	if in_wake:
		ball.add_external_accel(pull)


# What a ball in its way leaves with: aside, up, and along. `off` is where it is from the middle.
static func throw_off(way: Vector3, speed: float, off: Vector3) -> Vector3:
	var side := Vector3.UP.cross(way).normalized()
	if off.dot(side) < 0.0:
		side = -side
	return way * speed * 0.6 + side * THROW_SIDE + Vector3.UP * THROW_UP


# The same throw for a ball that was rolling: it goes on along its own way as fast as it did, and what of that went into the
# stone goes along the throw instead. Nobody leaves slower than they came.
static func keep_going(throw: Vector3, velocity: Vector3, off: Vector3) -> Vector3:
	var out := Vector3(off.x, 0.0, off.z).normalized()
	var came := Vector3(velocity.x, 0.0, velocity.z)
	var own := came - out * minf(0.0, came.dot(out))
	var flat := Vector3(throw.x, 0.0, throw.z)
	flat += own.normalized() * maxf(0.0, own.length() - flat.dot(own.normalized()))
	return flat.normalized() * maxf(flat.length(), came.length()) + Vector3.UP * throw.y


# How the air beside and behind a rolling ball of this size pulls a small one, INF where there is none. `along` is the way
# at that spot, `behind` how far back it is, `beside` how far off the way.
static func wake(along: Vector3, speed: float, velocity: Vector3, behind: float, beside: Vector3) -> Vector3:
	beside -= along * beside.dot(along)
	var out := Vector3(beside.x, 0.0, beside.z)
	if behind < WAKE_NEAR or behind > WAKE_FAR or out.length() > WAKE_WIDE or beside.y > RADIUS * 2.0:
		return Vector3.INF
	var fast := speed + WAKE_GAIN * clampf(behind / WAKE_GAIN_M, 0.0, 1.0)
	var pull := along * clampf((fast - velocity.dot(along)) * WAKE_GRIP, 0.0, WAKE_MOST)
	if behind > WAKE_CLOSE_FROM:
		pull -= (out * WAKE_CLOSE).limit_length(WAKE_CLOSE_MOST)
	return pull
