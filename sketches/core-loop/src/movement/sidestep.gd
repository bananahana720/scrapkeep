extends RefCounted

const BallState := preload("res://src/movement/ball_state.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rules := preload("res://src/movement/ball_rules.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# A sidestep carries the ball MPS times LASTS_S to one side and then hands back exactly the speed it lent.
const MPS := 24.0
const LASTS_S := 0.2
const WAIT_S := 1.3
const ROLLS_MPS := 2.0
# A key that leans less to the side than this says nothing about it.
const KEY_LEAN := 0.3

# The way it goes, and the speed that way the ball had before it.
var way := Vector3.ZERO
var had := 0.0
var left := 0.0
var wait := 0.0
var buffer := 0.0
# The way out of the danger at the ball, for a press without a direction key.
var hint := Vector3.ZERO


func stop() -> void:
	left = 0.0
	wait = 0.0
	buffer = 0.0
	hint = Vector3.ZERO


func tick(delta: float) -> void:
	wait = maxf(0.0, wait - delta)
	buffer = maxf(0.0, buffer - delta)


# One step of it. Whether it starts in this one. `free` is false while a cable holds the ball.
func apply(free: bool, state: BallState, intent: Intent, keys: Basis, body_state: PhysicsDirectBodyState3D, step: float) -> bool:
	if left > 0.0:
		left -= step
		if left <= 0.0001:
			left = 0.0
			# A wall may have taken some of it already, so never more than is left.
			var over: float = body_state.linear_velocity.dot(way) - had
			_add_rolling(body_state, state, -way * clampf(over, 0.0, MPS))
		return false
	if not free or wait > 0.0 or not (intent.aside_pressed or buffer > 0.0):
		return false
	buffer = 0.0
	wait = WAIT_S
	left = LASTS_S
	var v: Vector3 = body_state.linear_velocity
	way = _way_of(state, intent, keys, v)
	had = v.dot(way)
	_add_rolling(body_state, state, way * MPS)
	return true


# Square to the roll, to the side of the held key. Without a key it is the way out of the danger at the ball, else the right.
func _way_of(state: BallState, intent: Intent, keys: Basis, v: Vector3) -> Vector3:
	var right := Vector3(keys.x.x, 0.0, keys.x.z).normalized()
	var flat := Vector3(v.x, 0.0, v.z)
	var side := flat.normalized().cross(Vector3.UP) if flat.length() > ROLLS_MPS else right
	var wish: Vector3 = right * intent.move.x + right.cross(Vector3.DOWN) * intent.move.y
	var lean: float = wish.dot(side)
	if absf(lean) < KEY_LEAN:
		lean = hint.dot(side)
	var goes := side if lean >= 0.0 else -side
	return goes.slide(state.contact_normal).normalized() if state.grounded else goes


# A push that a rolling ball takes with its spin, so that the ground takes nothing of it.
static func _add_rolling(body_state: PhysicsDirectBodyState3D, state: BallState, push: Vector3) -> void:
	body_state.linear_velocity += push
	body_state.angular_velocity += Rules.roll_axis(push, state.contact_normal if state.grounded else Vector3.UP) / Tuning.RADIUS
