extends RefCounted

# Bodies are tracked here and checked with is_instance_valid, never read back from the physics
# server: get_collision_exceptions() errors once an excepted body has been freed.

const MARGIN := 0.25
const FALLBACK := 1.5
const STOPPED_MPS := 2.0

var _ball: RigidBody3D
var _radius: float
# instance id -> {"body", "rid"}: the RID ends an exception whose body has been freed, which the
# physics server would otherwise keep.
var _held := {}
var _pending := {}
# Of those, the ones a rolling ball is never set beside.
var _patient := {}
# Of the machines that give way, those struck on the way through and not yet left behind: id -> {"body", "reach"}.
var _passing := {}
var _query: PhysicsShapeQueryParameters3D


func _init(ball: RigidBody3D, radius: float) -> void:
	_ball = ball
	_radius = radius


func hold(body: PhysicsBody3D) -> void:
	_purge()
	var id := body.get_instance_id()
	_pending.erase(id)
	_patient.erase(id)
	if not _held.has(id):
		_ball.add_collision_exception_with(body)
		_held[id] = {"body": body, "rid": body.get_rid()}


# A ball that does not get clear is set beside the body after a while; with `while_stopped`, only once it
# has been that long below STOPPED_MPS.
func release(body, while_stopped := false) -> void:
	_purge()
	if not is_instance_valid(body):
		return
	var id: int = body.get_instance_id()
	if not _held.has(id):
		return
	if clear_of(body):
		_end(id)
	elif not _pending.has(id):
		_pending[id] = 0.0
		if while_stopped:
			_patient[id] = true


func holding(body) -> bool:
	return is_instance_valid(body) and _held.has(body.get_instance_id())


func releasing(body) -> bool:
	return is_instance_valid(body) and _pending.has(body.get_instance_id())


# One pass, one blow: a body struck on the way through stays struck until the ball has left all of it behind,
# whatever hangs off it.
func struck_through(body: PhysicsBody3D) -> void:
	var reach := 0.0
	for node in _shapes(body):
		var off: Vector3 = node.global_transform.origin - body.global_position
		reach = maxf(reach, Vector2(off.x, off.z).length() + _half_width(node.shape))
	_passing[body.get_instance_id()] = {"body": body, "reach": reach + _radius + MARGIN}


func passing(body) -> bool:
	return is_instance_valid(body) and _passing.has(body.get_instance_id())


func step(delta: float) -> void:
	_purge()
	for id in _passing.keys():
		var body = _passing[id]["body"]
		if not is_instance_valid(body) or not body.is_inside_tree():
			_passing.erase(id)
			continue
		var off: Vector3 = _ball.global_position - body.global_position
		if Vector2(off.x, off.z).length() > _passing[id]["reach"]:
			_passing.erase(id)
	for id in _pending.keys():
		var body = _held[id]["body"]
		var rolling := _patient.has(id) and _ball.linear_velocity.length() >= STOPPED_MPS
		_pending[id] = 0.0 if rolling else _pending[id] + delta
		if clear_of(body):
			_end(id)
		elif _pending[id] >= FALLBACK:
			_set_beside(body, _patient.has(id))
			_end(id)


func _purge() -> void:
	for id in _held.keys():
		if not is_instance_valid(_held[id]["body"]):
			_end(id)


func _end(id: int) -> void:
	var entry: Dictionary = _held[id]
	_held.erase(id)
	_pending.erase(id)
	_patient.erase(id)
	if is_instance_valid(_ball):
		PhysicsServer3D.body_remove_collision_exception(_ball.get_rid(), entry["rid"])


func _shapes(body: Node) -> Array:
	var out: Array = []
	var body_3d := body as CollisionObject3D
	if body_3d == null:
		return out
	for owner_id in body_3d.get_shape_owners():
		if body_3d.is_shape_owner_disabled(owner_id):
			continue
		var at := body_3d.global_transform * body_3d.shape_owner_get_transform(owner_id)
		for i in body_3d.shape_owner_get_shape_count(owner_id):
			var shape := body_3d.shape_owner_get_shape(owner_id, i)
			if shape != null:
				out.append({"shape": shape, "global_transform": at, "owner": owner_id})
	return out


# A body taken out of the tree touches nothing, though it may live on until the end of the frame.
func clear_of(body: PhysicsBody3D) -> bool:
	if not body.is_inside_tree():
		return true
	var at := _ball.global_position
	for node in _shapes(body):
		var shape = node.shape
		var centre: Vector3 = node.global_transform.origin
		if shape is CylinderShape3D or shape is CapsuleShape3D:
			var flat: float = Vector2(at.x - centre.x, at.z - centre.z).length()
			var above: float = absf(at.y - centre.y) - float(shape.get("height")) * 0.5
			if flat <= shape.radius + _radius + MARGIN and above <= _radius + MARGIN:
				return false
		elif shape is SphereShape3D:
			if at.distance_to(centre) <= shape.radius + _radius + MARGIN:
				return false
		elif _overlaps(body, node):
			return false
	return true


func _overlaps(body: PhysicsBody3D, node: Dictionary) -> bool:
	if not _ball.is_inside_tree():
		return false
	if _query == null:
		_query = PhysicsShapeQueryParameters3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = _radius + MARGIN
		_query.shape = sphere
	_query.transform = Transform3D(Basis.IDENTITY, _ball.global_position)
	_query.collision_mask = body.collision_layer
	_query.exclude = [_ball.get_rid()]
	for hit in _ball.get_world_3d().direct_space_state.intersect_shape(_query, 16):
		if hit["collider"] == body and body.shape_find_owner(int(hit["shape"])) == node.owner:
			return true
	return false


func _half_width(shape: Shape3D) -> float:
	if shape is CylinderShape3D or shape is CapsuleShape3D or shape is SphereShape3D:
		return shape.radius
	var box: AABB = shape.get_debug_mesh().get_aabb()
	return Vector2(box.size.x, box.size.z).length() * 0.5


# Beside a machine that gives way is beside its own middle: what hangs out from it is left out.
func _set_beside(body: PhysicsBody3D, own_middle := false) -> void:
	var at := _ball.global_position
	var reach := 0.0
	var centre: Vector3 = body.global_position
	for node in _shapes(body):
		var off: Vector3 = node.global_transform.origin - body.global_position
		if own_middle and Vector2(off.x, off.z).length() > _half_width(node.shape):
			continue
		reach = maxf(reach, _half_width(node.shape))
		if not own_middle:
			centre = node.global_transform.origin
	var out := Vector3(at.x - centre.x, 0.0, at.z - centre.z)
	if out.length() < 0.05:
		var v := _ball.linear_velocity
		out = Vector3(-v.x, 0.0, -v.z) if Vector2(v.x, v.z).length() > 0.1 else Vector3.BACK
	out = out.normalized() * (reach + _radius + MARGIN)
	var spot := Vector3(centre.x + out.x, at.y, centre.z + out.z)
	_ball.teleport(spot, _ball.linear_velocity)
