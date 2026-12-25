extends RefCounted

# A machine far from the ball moves by calculation and walks through what stands on the land: a ramp, a skip, a Warden's
# iron. Its first sweep near the ball finds it inside, and the engine pushes it out in a single step, which reads as a
# speed of 100 m/s and more. Here it comes out over several steps instead. Its own speed is its own: only the push has
# a pace. Until it is out it stands still for the engine, so its way out neither pushes the ball nor takes speed from
# it, and a ball that rams it bounces as off any other.

const Tuning := preload("res://src/movement/tuning.gd")

const PACE_MPS := 8.0
# Any machine that lands, or brushes a ledge, is set right by a hand's breadth in one step, and that is no way out of
# iron: 18 to 39 m/s, measured in one fight in each of four parks. So later than its first step near the ball only a
# push over 45 counts, still under what the ball bears (SolidWatch.LIMIT_MPS).
const SHOVE_MPS := 45.0
# Pushed to and fro between two pieces of iron, or still in it after this long, it goes up instead. At the last it takes
# the engine's push whole.
const UP_AFTER_S := 0.4
const OUT_BY_S := 1.4
# Never down through the floor: iron that reaches into it, like a Warden's skirt, is left sideways, and that may take longer.
const ASIDE_BY_S := 3.0
# A machine on its feet is pushed about a millimetre each step.
const CLEAR_M := 0.01
# A sheet of iron through its middle pushes it both ways at once, and it would stay: this deep in, it goes up.
const DEEP_M := 0.1
const BALL_ROOM_M := 0.1

var inside := false
# It turned near inside iron and has not begun to fight. One that is shoved in the middle of a fight keeps its clock.
var waits := false
var _seconds := 0.0
var _up := false
var _last_push := Vector3.ZERO
var _depth := 0.0
var _aside := Vector3.ZERO
var _iron_at := Vector3.INF


# After the body's own move_and_slide from `start` at `speed`: leaves it no more of a push out of something solid than
# one step's share. `fresh` says that it has just come near: then it is looked at even if the engine did not push it.
func settle(body: CharacterBody3D, start: Vector3, speed: float, ball: Vector3, fresh: bool) -> void:
	var from := Transform3D(body.global_basis, start)
	var own := speed
	var delta := body.get_physics_process_delta_time()
	var moved := body.global_position - start
	var most := (own + body.get_platform_velocity().length() + (PACE_MPS if fresh or inside else SHOVE_MPS)) * delta
	var shoved := moved.length_squared() > most * most
	if not inside and not fresh and not shoved:
		return
	var push := _push(body, from)
	var held := push.length() < CLEAR_M
	if held and (_depth < DEEP_M or _seconds > OUT_BY_S):
		stop(body)
		return
	if not inside:
		if not shoved and _depth < DEEP_M:
			return
		inside = true
		waits = fresh
		_seconds = 0.0
		_up = false
		_aside = Vector3.ZERO
		_last_push = push
		PhysicsServer3D.body_set_mode(body.get_rid(), PhysicsServer3D.BODY_MODE_STATIC)
	_seconds += delta
	if _seconds > OUT_BY_S:
		# Wedged for good, it fights from where it stands.
		waits = false
		if _aside == Vector3.ZERO or _seconds > ASIDE_BY_S:
			return
	if _aside == Vector3.ZERO and -push.y > Vector2(push.x, push.z).length():
		_aside = _off_the_middle(body, from.origin)
	_up = _up or _seconds > UP_AFTER_S or held or push.dot(_last_push) < 0.0
	_last_push = push
	var step := push.limit_length(PACE_MPS * delta)
	if _aside != Vector3.ZERO:
		step = (_aside * PACE_MPS * delta + Vector3.UP * maxf(0.0, push.y)).limit_length(PACE_MPS * delta)
	elif _up:
		step = Vector3.UP * PACE_MPS * delta
	var rest := (moved - push).limit_length(own * delta)
	var way := step.normalized()
	rest -= way * minf(0.0, rest.dot(way))
	body.global_position = from.origin + _past_ball(body, from.origin, step + rest, ball)


func stop(body: CharacterBody3D) -> void:
	_seconds = 0.0
	if inside:
		inside = false
		waits = false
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
	_depth = 0.0
	if result.get_collision_count() > 0:
		_depth = result.get_collision_depth()
		_iron_at = _middle(result.get_collider() as CollisionObject3D, result.get_collider_shape())
	return result.get_travel()


func _middle(iron: CollisionObject3D, shape: int) -> Vector3:
	if iron == null:
		return Vector3.INF
	return iron.global_transform * iron.shape_owner_get_transform(iron.shape_find_owner(shape)).origin


# Level, away from the middle of the iron. From the very middle, the way the body faces away from.
func _off_the_middle(body: CharacterBody3D, at: Vector3) -> Vector3:
	var out := Vector3(at.x - _iron_at.x, 0.0, at.z - _iron_at.z) if _iron_at.is_finite() else Vector3.ZERO
	if out.length() < 0.1:
		out = Vector3(body.global_basis.z.x, 0.0, body.global_basis.z.z)
	return out.normalized() if out.length() > 0.001 else Vector3.RIGHT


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
