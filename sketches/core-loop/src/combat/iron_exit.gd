extends RefCounted

# A machine far from the ball moves by calculation and walks through what stands on the land: a ramp, a skip, a Warden's
# iron. Its first sweep near the ball finds it inside, and the engine pushes it out in a single step, which reads as a
# speed of 100 m/s and more. Here it comes out over several steps instead. Its own speed is its own: only the push has
# a pace. Until it is out it stands still for the engine, so its way out neither pushes the ball nor takes speed from
# it, and a ball that rams it bounces as off any other.

const Tuning := preload("res://src/movement/tuning.gd")

const PACE_MPS := 8.0
# Pushed to and fro between two pieces of iron, or still in it after this long, it goes up instead. At the last it takes
# the engine's push whole.
const UP_AFTER_S := 0.4
const OUT_BY_S := 1.4
# A machine on its feet is pushed about a millimetre each step.
const CLEAR_M := 0.01
const BALL_ROOM_M := 0.1

var inside := false
var _seconds := 0.0
var _up := false
var _last_push := Vector3.ZERO


# The body's own move_and_slide, and no more of a push out of something solid than one step's share.
func slide(body: CharacterBody3D, ball: Vector3) -> void:
	var from := body.global_transform
	var own := body.velocity.length()
	body.move_and_slide()
	var delta := body.get_physics_process_delta_time()
	var moved := body.global_position - from.origin
	var most := (own + body.get_platform_velocity().length() + PACE_MPS) * delta
	if not inside and moved.length_squared() <= most * most:
		return
	var push := _push(body, from)
	if push.length() < CLEAR_M:
		stop(body)
		return
	if not inside:
		inside = true
		_seconds = 0.0
		_up = false
		_last_push = push
		PhysicsServer3D.body_set_mode(body.get_rid(), PhysicsServer3D.BODY_MODE_STATIC)
	_seconds += delta
	if _seconds > OUT_BY_S:
		return
	_up = _up or _seconds > UP_AFTER_S or push.dot(_last_push) < 0.0
	_last_push = push
	var step := push.limit_length(PACE_MPS * delta)
	if _up:
		step = Vector3.UP * PACE_MPS * delta
	var rest := (moved - push).limit_length(own * delta)
	var way := step.normalized()
	rest -= way * minf(0.0, rest.dot(way))
	body.global_position = from.origin + _past_ball(body, from.origin, step + rest, ball)


func stop(body: CharacterBody3D) -> void:
	if inside:
		inside = false
		PhysicsServer3D.body_set_mode(body.get_rid(), PhysicsServer3D.BODY_MODE_KINEMATIC)


# How the engine would push the body out where it stands, with no movement of its own.
func _push(body: CharacterBody3D, from: Transform3D) -> Vector3:
	var query := PhysicsTestMotionParameters3D.new()
	query.from = from
	query.motion = Vector3.ZERO
	query.margin = body.safe_margin
	query.recovery_as_collision = true
	var result := PhysicsTestMotionResult3D.new()
	PhysicsServer3D.body_test_motion(body.get_rid(), query, result)
	return result.get_travel()


# Never through the ball: a way that leads to it goes round it.
func _past_ball(body: CharacterBody3D, from: Vector3, step: Vector3, ball: Vector3) -> Vector3:
	var to := ball - from
	var tall: float = body.half_height + Tuning.RADIUS
	var flat := Vector3(to.x, 0.0, to.z)
	var room: float = body.radius + Tuning.RADIUS + BALL_ROOM_M + step.length()
	if absf(to.y) > tall or flat.length() > room or flat.length() < 0.01:
		return step
	var at_ball := flat.normalized()
	var into := step.dot(at_ball)
	if into <= 0.0:
		return step
	var round_it := step - at_ball * into
	if round_it.length() >= step.length() * 0.5:
		return round_it
	var side := at_ball.cross(Vector3.UP)
	return side * step.length() * (1.0 if round_it.dot(side) >= 0.0 else -1.0)
