extends Node

# Runs after everything that moves an enemy and before the physics step. The engine reads a body's
# one-step move or turn as its speed, so an enemy set down somewhere else (a step up, a lift onto
# the ground, a leap) or swung round with a wide part out would throw a ball it meets there. Such
# a body passes through the ball instead. A ball that comes into it on the way has met it all the
# same, so the guard tells the player of that contact.

const SolidWatch := preload("res://src/movement/solid_watch.gd")
const Contact := preload("res://src/movement/contact.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# How far off a body's centre can be while a part of it meets the ball: the crane's gate hangs
# 8.6 m out at full size.
const REACH := 16.0

var _ball: RigidBody3D
var _exceptions
# Body -> the side the ball was coming in by.
var _held := {}
# Instance ids of bodies whose contact with the ball is told, until the ball is out of them.
var _told := {}


func _init(ball: RigidBody3D, exceptions) -> void:
	_ball = ball
	_exceptions = exceptions
	process_physics_priority = 1000


func _physics_process(delta: float) -> void:
	# Let go a step late: the move that was a snap has been taken by then.
	for body in _held:
		if is_instance_valid(body):
			_exceptions.release(body)
			_tell(body, _held[body])
	_held.clear()
	for id in _told.keys():
		if not _exceptions.holding(instance_from_id(id)):
			_told.erase(id)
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
			if get_parent().touches(body):
				_told[body.get_instance_id()] = true
			_held[body] = _side(body, was.origin)
			_exceptions.hold(body)


# Still passing after its release means that the ball is in it. Only a ball on its way in has met it.
func _tell(body: PhysicsBody3D, side: Vector3) -> void:
	var player := get_parent()
	if not _exceptions.releasing(body) or _told.has(body.get_instance_id()):
		return
	if player.pre_contact_velocity().dot(body.global_position - _ball.global_position) > 0.0:
		_told[body.get_instance_id()] = true
		player.touch_body(body, side)


# The contact normal the ball would have had on its way, had the body stayed where it stood. The engine still has it
# there. A ball whose way led past it leaves the way it came.
# The ball may be in the body already, by less than its last step, and a cast does not see a body it starts in: so it
# starts one step back. The engine tells of a contact once the ball has bounced off for a step: so the normal is
# taken from there.
func _side(body: PhysicsBody3D, stood: Vector3) -> Vector3:
	var way: Vector3 = get_parent().pre_contact_velocity()
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS
	query.shape = sphere
	var step := way * get_physics_process_delta_time()
	var from := _ball.global_position - step
	query.transform = Transform3D(Basis.IDENTITY, from)
	query.motion = way.normalized() * REACH
	query.collision_mask = body.collision_layer
	var others: Array[RID] = [_ball.get_rid()]
	for other in get_tree().get_nodes_in_group("enemy"):
		if other is CollisionObject3D and other != body:
			others.append(other.get_rid())
	query.exclude = others
	var free: PackedFloat32Array = _ball.get_world_3d().direct_space_state.cast_motion(query)
	if free.is_empty() or free[1] >= 1.0:
		return -way
	return Contact.normal_between(from + query.motion * free[1] - step * _ball.physics_material_override.bounce, stood)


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
