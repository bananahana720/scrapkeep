extends Node3D
# A stone ball as big as a house on its way up a slope, one turn at a time. After every turn it lies on its flat side and
# is stuck. It rocks there: the first knock is the flat side coming down, the second is the ball tipping onto the edge of
# it. For one second it stands on that edge and weighs nothing. Whoever is behind it in that second sends it on a turn.
# It waits on and on, it never rolls back, and nothing here touches the player's ball.

const GreatPath := preload("res://src/world/great_path.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# "long" and "short", as on the round.
signal knocked(kind: String, at: Vector3)
signal pushed(turns_left: int, strength: float)
signal arrived

enum { STUCK, ROLLING, HOME }

const RADIUS := GreatBall.RADIUS
const TURN_M := GreatBall.TURN_M
# One rocking: down on the flat, up on the edge, loose for a second, back again.
const ROCK_S := 3.2
const SHORT_AT_S := 0.45
const LOOSE_S := 1.0
# How near behind it a push counts, and from how slow. A touch is enough.
const PUSH_REACH_M := 1.1
const PUSH_FROM := 1.0
# It starts a turn at this speed, more for a harder push, and comes onto its flat side at the slow end.
const TURN_SPEED := Vector2(9.0, 16.0)
const TURN_END := 5.0
const PUSH_FULL := 34.0
# A second small ball that keeps pace beside the player's: how far apart, and how quickly it finds its place.
const MATE_SIDE_M := 4.5
const MATE_BACK_M := 42.0
const MATE_SPEED := 24.0

var state := STUCK
var turns_left := 0
var clock := 0.0
var gone := 0.0
var ball
var mate := Vector3.ZERO
var _path := GreatPath.new()
var _ground: Callable
var _body: AnimatableBody3D
var _speed := 0.0
var _from := 0.0
var _long := false
var _short := false


# `rows` as for the round, bottom to top. It comes to rest at the end of them, `turns` turns after the start.
# `ground` gives the height at (x, z).
func setup(ball_ref, rows: Array, turns: int, ground: Callable) -> void:
	ball = ball_ref
	_ground = ground
	_path.setup(rows)
	_body = AnimatableBody3D.new()
	_body.sync_to_physics = false
	var shape := CollisionShape3D.new()
	var round_shape := SphereShape3D.new()
	round_shape.radius = RADIUS
	shape.shape = round_shape
	_body.add_child(shape)
	add_child(_body)
	reset(turns)


func reset(turns: int) -> void:
	turns_left = turns
	gone = _path.lap_m() - turns * TURN_M
	clock = 0.0
	state = STUCK
	_long = false
	_short = false
	_place()
	mate = _behind(RADIUS + 1.5, MATE_SIDE_M)


func body() -> Node3D:
	return _body


func centre() -> Vector3:
	return _body.position


func loose() -> bool:
	return state == STUCK and clock >= SHORT_AT_S and clock < SHORT_AT_S + LOOSE_S


func way() -> Vector3:
	return _path.along(gone).way


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	match state:
		STUCK:
			_step_stuck(delta)
		ROLLING:
			_step_roll(delta)
	_place()
	_step_mate(delta)


func _step_stuck(delta: float) -> void:
	if not _long:
		_long = true
		knocked.emit("long", centre())
	clock += delta
	if not _short and clock >= SHORT_AT_S:
		_short = true
		knocked.emit("short", centre())
	if loose() and turns_left > 0:
		var strength := _push()
		if strength > 0.0:
			turns_left -= 1
			state = ROLLING
			_from = gone
			_speed = lerpf(TURN_SPEED.x, TURN_SPEED.y, strength)
			pushed.emit(turns_left, strength)
			return
	if clock >= ROCK_S:
		clock -= ROCK_S
		_long = false
		_short = false


# 0 when nobody is behind it, else up to 1 by how fast they come.
func _push() -> float:
	var off: Vector3 = to_local(ball.ball_position()) - centre()
	var on: Vector3 = way()
	var speed: float = ball.state.velocity.dot(global_basis * on)
	if off.length() > RADIUS + Tuning.RADIUS + PUSH_REACH_M + maxf(0.0, speed) * 0.05 or off.dot(on) > -RADIUS * 0.3 or speed < PUSH_FROM:
		return 0.0
	return clampf(speed / PUSH_FULL, 0.05, 1.0)


# The speed falls evenly over the metres of one turn.
func _step_roll(delta: float) -> void:
	var into := clampf((gone - _from) / TURN_M, 0.0, 1.0)
	gone += sqrt(lerpf(_speed * _speed, TURN_END * TURN_END, into)) * delta
	if gone < _from + TURN_M:
		return
	gone = _from + TURN_M
	clock = 0.0
	_long = false
	_short = false
	state = STUCK
	if turns_left == 0:
		state = HOME
		knocked.emit("long", centre())
		arrived.emit()


# How far it is tipped off its flat side, in radians.
func tipped() -> float:
	if state == ROLLING:
		return GreatBall.turned(gone - _from)
	if state == HOME:
		return 0.0
	var up := smoothstep(0.1, SHORT_AT_S, clock) - smoothstep(SHORT_AT_S + LOOSE_S, ROCK_S, clock)
	return GreatBall.FLAT_HALF * 0.9 * up


func _place() -> void:
	var spot := _path.along(gone)
	var turn := tipped()
	var side: Vector3 = Vector3.UP.cross(spot.way).normalized()
	var frame := Basis(side, Vector3.UP, side.cross(Vector3.UP))
	_body.transform = Transform3D(frame * Basis(Vector3.RIGHT, turn), spot.at + Vector3.UP * GreatBall.height(turn))


func _behind(back: float, beside: float) -> Vector3:
	var spot := _path.along(gone)
	var side: Vector3 = Vector3.UP.cross(spot.way).normalized()
	var at: Vector3 = spot.at - spot.way * back + side * beside
	return Vector3(at.x, _ground.call(at.x, at.z) + Tuning.RADIUS, at.z)


# It keeps level with whoever comes up behind, on the free side, and goes as fast as they do.
func _step_mate(delta: float) -> void:
	var off: Vector3 = to_local(ball.ball_position()) - centre()
	var on: Vector3 = way()
	var side: Vector3 = Vector3.UP.cross(on).normalized()
	var back := clampf(-off.dot(on), RADIUS + 1.5, MATE_BACK_M)
	var beside := off.dot(side)
	var near := off.dot(on) < 0.0 and -off.dot(on) < MATE_BACK_M + RADIUS and absf(beside) < 24.0
	if not near:
		back = RADIUS + 1.5
		beside = 0.0
	var want := _behind(back, beside + (MATE_SIDE_M if beside < 0.0 else -MATE_SIDE_M))
	mate = mate.move_toward(want, (MATE_SPEED + ball.state.velocity.length() * 1.3) * delta)
