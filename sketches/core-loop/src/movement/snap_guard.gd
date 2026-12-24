extends Node

# Runs after everything that moves an enemy and before the physics step. The engine reads a body's
# one-step move or turn as its speed, so an enemy set down somewhere else (a step up, a lift onto
# the ground, a leap) or swung round with a wide part out would throw a ball it meets there. Such
# a body passes through the ball instead.

const SolidWatch := preload("res://src/movement/solid_watch.gd")

# How far off a body's centre can be while a part of it meets the ball: the crane's gate hangs
# 8.6 m out at full size.
const REACH := 16.0

var _ball: RigidBody3D
var _exceptions
var _held: Array = []


func _init(ball: RigidBody3D, exceptions) -> void:
	_ball = ball
	_exceptions = exceptions
	process_physics_priority = 1000


func _physics_process(delta: float) -> void:
	# Let go a step late: the move that was a snap has been taken by then.
	for body in _held:
		if is_instance_valid(body):
			_exceptions.release(body)
	_held.clear()
	var at := _ball.global_position
	for body in get_tree().get_nodes_in_group("enemy"):
		# A pass-through someone else holds is theirs to end.
		if not (body is PhysicsBody3D) or (_exceptions.holding(body) and not _exceptions.releasing(body)):
			continue
		var was: Transform3D = PhysicsServer3D.body_get_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM)
		var to: Vector3 = body.global_position
		if Geometry3D.get_closest_point_to_segment(at, was.origin, to).distance_to(at) > REACH:
			continue
		var limit := SolidWatch.LIMIT_MPS * delta
		if was.origin.distance_to(to) > limit or _swept(body, was.basis) > limit:
			_exceptions.hold(body)
			_held.append(body)


# How far the far end of the body's widest part travels in this turn. A round shape on the body's
# own axis has no such end.
func _swept(body: PhysicsBody3D, was: Basis) -> float:
	var now := body.global_basis.orthonormalized()
	var turn := was.orthonormalized().get_rotation_quaternion().angle_to(now.get_rotation_quaternion())
	if turn < 0.01:
		return 0.0
	var reach := 0.0
	for id in body.get_shape_owners():
		if body.is_shape_owner_disabled(id):
			continue
		var at := body.shape_owner_get_transform(id).origin
		var off := Vector2(at.x, at.z).length()
		for i in body.shape_owner_get_shape_count(id):
			var shape := body.shape_owner_get_shape(id, i)
			if shape is SphereShape3D or shape is CylinderShape3D or shape is CapsuleShape3D:
				if off > 0.1:
					reach = maxf(reach, off + shape.radius)
			else:
				var size := shape.get_debug_mesh().get_aabb().size
				reach = maxf(reach, off + Vector2(size.x, size.z).length() * 0.5)
	return turn * reach
