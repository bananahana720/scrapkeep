extends Node3D
# A stone ball as big as a house on its way up a slope, one turn at a time. After every turn it lies on its flat side and
# is stuck. It rocks there: the first knock is the flat side coming down, the second is the ball tipping onto the edge of
# it. For one second it stands on that edge and weighs nothing. Whoever is behind it in that second sends it on a turn,
# and whoever comes glowing sends it on three. At any other time a push grinds it a little way on: no push does nothing.
# While it rolls, the air behind it takes the pusher along, as on the round.
# It waits on and on, it never rolls back, and it never takes the player's ball.

const GreatPath := preload("res://src/world/great_path.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const BallGlow := preload("res://src/movement/ball_glow.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# "long" and "short", as on the round.
signal knocked(kind: String, at: Vector3)
# `carry` is the speed along the way the pusher goes on with. Whoever owns the player's ball applies it.
signal pushed(turns_left: int, strength: float, steamed: bool, carry: float)
signal shoved(strength: float)
# Once, when it has left its steady speed for good. The music follows it down from here.
signal slowed
# It is over the top. It still rocks once each way.
signal arrived
# From here on it lies still for good.
signal rested

enum { STUCK, ROLLING, HOME }

const RADIUS := GreatBall.RADIUS
const TURN_M := GreatBall.TURN_M
# One rocking: down on the flat, up on the edge, loose for a second, back again.
const ROCK_S := 3.2
const SHORT_AT_S := 0.45
const LOOSE_S := 1.0
# At the top: once back towards its pushers, once on, each smaller than any rock before.
const LAST_ROCK_S := 2.2
const LAST_ROCKS := [-0.6, 0.25]
# How near behind it a push counts, and from how slow. A touch is enough.
const PUSH_REACH_M := 1.1
const PUSH_FROM := 0.6
const PUSH_FULL := 34.0
# The stone stops whoever runs into it, so a push is as strong as the best run of this long before.
const RUN_KEPT_S := 0.6
# Leaning on it in the loose second is still a push worth having.
const PUSH_LEAST := 0.25
# It starts a turn at this speed, more for a harder push, and comes onto its flat side at the slow end.
const TURN_SPEED := Vector2(14.0, 22.0)
const TURN_END := 6.0
# Steam: the glow is spent, it goes three turns, and starts them faster.
const STEAM_TURNS := 3
const STEAM_SPEED := 27.0
# It leaves faster than its pusher runs, so it never stands in their way.
const AHEAD := 1.5
# Out of the loose second: how fast it grinds off, and how hard the ground holds it.
const SHOVE_SPEED := Vector2(1.2, 6.0)
const SHOVE_GRIP := 8.0
const SHOVE_EVERY_S := 0.5
# A second small ball that keeps pace beside the player's: how far apart, how far in front, and how quickly it finds its
# place. It changes sides only when the player is well over.
const MATE_SIDE_M := 4.5
const MATE_SWAP_M := 2.0
const MATE_AHEAD_M := 1.5
const MATE_BACK_M := 42.0
const MATE_SPEED := 24.0

var state := STUCK
var turns_left := 0
var clock := 0.0
var gone := 0.0
var ball
# The glow of the player's ball. Without one a push is never steam.
var glow: BallGlow
var mate := Vector3.ZERO
var _path := GreatPath.new()
var _ground: Callable
var _body: GreatBall.GreatBody
var _speed := 0.0
var _from := 0.0
var _to := 0.0
var _tip_from := 0.0
var _tip_to := 0.0
var _long := false
var _short := false
var _slowed := false
var _slide := 0.0
var _shove_in := 0.0
var _run := 0.0
var _run_age := 0.0
var _mate_side := 1.0


# `rows` as for the round, bottom to top. It comes to rest at the end of them, `turns` turns after the start.
# `ground` gives the height at (x, z).
func setup(ball_ref, rows: Array, turns: int, ground: Callable) -> void:
	ball = ball_ref
	_ground = ground
	_path.setup(rows)
	_body = GreatBall.GreatBody.new()
	add_child(_body)
	reset(turns)


# With no turns to go it has just come over the top.
func reset(turns: int) -> void:
	turns_left = turns
	gone = _notch(turns)
	clock = 0.0
	state = STUCK
	_slowed = false
	_slide = 0.0
	_shove_in = 0.0
	_run = 0.0
	_settle()
	if turns == 0:
		_rest()
	_place()
	mate = _behind(RADIUS + 1.5, MATE_SIDE_M)


func body() -> GreatBall.GreatBody:
	return _body


func centre() -> Vector3:
	return to_local(_body.global_position)


func loose() -> bool:
	return state == STUCK and clock >= SHORT_AT_S and clock < SHORT_AT_S + LOOSE_S


func way() -> Vector3:
	return _path.along(gone).way


func speed() -> float:
	return sqrt(lerpf(_speed * _speed, TURN_END * TURN_END, _into())) if state == ROLLING else 0.0


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if not _slowed:
		_slowed = true
		slowed.emit()
	_step_run(delta)
	match state:
		STUCK:
			_step_stuck(delta)
		ROLLING:
			_step_roll(delta)
			_step_wake()
		HOME:
			_step_home(delta)
	_place()
	_body.step_line(ball)
	_step_mate(delta)


# Where it lies with so many turns to go.
func _notch(turns: int) -> float:
	return _path.lap_m() - turns * TURN_M


func _settle() -> void:
	_long = false
	_short = false


func _step_run(delta: float) -> void:
	var run: float = ball.state.velocity.dot(global_basis * way())
	_run_age += delta
	if run >= _run or _run_age > RUN_KEPT_S:
		_run = run
		_run_age = 0.0


func _step_stuck(delta: float) -> void:
	if not _long:
		_long = true
		knocked.emit("long", centre())
	clock += delta
	if not _short and clock >= SHORT_AT_S:
		_short = true
		knocked.emit("short", centre())
	_shove_in = maxf(0.0, _shove_in - delta)
	var strength := _push()
	if strength > 0.0 and loose():
		_send(maxf(strength, PUSH_LEAST))
		return
	if strength > 0.0 and _shove_in <= 0.0:
		_shove_in = SHOVE_EVERY_S
		_slide = maxf(_slide, lerpf(SHOVE_SPEED.x, SHOVE_SPEED.y, strength))
		shoved.emit(strength)
	_step_slide(delta)
	if clock >= ROCK_S:
		clock -= ROCK_S
		_settle()


func _step_slide(delta: float) -> void:
	if _slide <= 0.0:
		return
	gone += _slide * delta
	_slide = maxf(0.0, _slide - SHOVE_GRIP * delta)
	if gone < _notch(turns_left - 1):
		return
	turns_left -= 1
	if turns_left == 0:
		_rest()


# 0 when nobody is behind it, else up to 1 by how fast they came.
func _push() -> float:
	var off: Vector3 = to_local(ball.ball_position()) - centre()
	var on: Vector3 = way()
	var run: float = ball.state.velocity.dot(global_basis * on)
	if off.length() > RADIUS + Tuning.RADIUS + PUSH_REACH_M + maxf(0.0, run) * 0.05 or off.dot(on) > -RADIUS * 0.3 or _run < PUSH_FROM:
		return 0.0
	return clampf(_run / PUSH_FULL, 0.02, 1.0)


func _send(strength: float) -> void:
	var steamed := glow != null and glow.hot()
	var turns := mini(turns_left, STEAM_TURNS if steamed else 1)
	# Ground most of the way to the next place already: that one is not worth a push.
	if turns < turns_left and _notch(turns_left - turns) - gone < TURN_M * 0.4:
		turns += 1
	_speed = STEAM_SPEED if steamed else lerpf(TURN_SPEED.x, TURN_SPEED.y, strength)
	_speed = maxf(_speed, _run + AHEAD)
	_from = gone
	_tip_from = tipped()
	turns_left -= turns
	_to = _notch(turns_left)
	_tip_to = turns * TAU
	_short = true
	_slide = 0.0
	state = ROLLING
	if steamed:
		glow.reset()
	pushed.emit(turns_left, strength, steamed, _speed)


# The speed falls evenly over the metres of the way to the next place.
func _step_roll(delta: float) -> void:
	var before := _rolled()
	gone += speed() * delta
	if gone >= _to:
		gone = _to
		clock = 0.0
		_settle()
		state = STUCK
		if turns_left == 0:
			_rest()
		return
	var now := _rolled()
	if floorf(now / TAU) > floorf(before / TAU):
		_short = false
		knocked.emit("long", centre())
	if not _short and fposmod(now, TAU) >= GreatBall.FLAT_HALF:
		_short = true
		knocked.emit("short", centre())


func _step_wake() -> void:
	var on := way()
	var off: Vector3 = to_local(ball.ball_position()) - centre()
	var behind := -off.dot(on)
	var then := _path.along(maxf(0.0, gone - behind))
	var pull := GreatBall.wake(global_basis * then.way, speed(), ball.state.velocity, behind, ball.ball_position() - to_global(then.at))
	if pull.is_finite():
		ball.add_external_accel(pull)


func _rest() -> void:
	gone = _path.lap_m()
	state = HOME
	clock = 0.0
	_slide = 0.0
	knocked.emit("long", centre())
	arrived.emit()


func _step_home(delta: float) -> void:
	var before := clock
	clock += delta
	for i in range(1, LAST_ROCKS.size() + 1):
		if before < i * LAST_ROCK_S and clock >= i * LAST_ROCK_S:
			knocked.emit("short", centre())
			if i == LAST_ROCKS.size():
				rested.emit()


func _into() -> float:
	return clampf((gone - _from) / maxf(_to - _from, 0.01), 0.0, 1.0)


func _rolled() -> float:
	return lerpf(_tip_from, _tip_to, _into())


# How far it is tipped off its flat side, in radians.
func tipped() -> float:
	if state == ROLLING:
		return wrapf(_rolled(), -PI, PI)
	if state == HOME:
		var rock := int(clock / LAST_ROCK_S)
		return GreatBall.FLAT_HALF * LAST_ROCKS[rock] * sin(PI * fmod(clock, LAST_ROCK_S) / LAST_ROCK_S) if rock < LAST_ROCKS.size() else 0.0
	var up := smoothstep(0.1, SHORT_AT_S, clock) - smoothstep(SHORT_AT_S + LOOSE_S, ROCK_S, clock)
	return GreatBall.FLAT_HALF * 0.9 * up


func _place() -> void:
	var spot := _path.along(gone)
	var turn := tipped()
	_body.carry(to_global(spot.at + Vector3.UP * GreatBall.height(turn)), global_basis * spot.way, speed(), turn)


func _behind(back: float, beside: float) -> Vector3:
	var spot := _path.along(gone)
	var side: Vector3 = Vector3.UP.cross(spot.way).normalized()
	var at: Vector3 = spot.at - spot.way * back + side * beside
	return Vector3(at.x, _ground.call(at.x, at.z) + Tuning.RADIUS, at.z)


# It keeps level with whoever comes up behind, on the free side, and goes as fast as they do. Alone it leans on the stone.
func _step_mate(delta: float) -> void:
	var off: Vector3 = to_local(ball.ball_position()) - centre()
	var on: Vector3 = way()
	var side: Vector3 = Vector3.UP.cross(on).normalized()
	var beside := off.dot(side)
	var behind := -off.dot(on)
	if behind < 0.0 or behind > MATE_BACK_M + RADIUS or absf(beside) > 24.0:
		behind = 0.0
		beside = 0.0
	if beside * _mate_side > MATE_SWAP_M:
		_mate_side = -_mate_side
	var want := _behind(clampf(behind - MATE_AHEAD_M, RADIUS + 1.5, MATE_BACK_M), beside + MATE_SIDE_M * _mate_side)
	mate = mate.move_toward(want, (MATE_SPEED + ball.state.velocity.length() * 1.3) * delta)
