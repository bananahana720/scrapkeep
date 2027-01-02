extends RefCounted

# Bodies are tracked here and checked with is_instance_valid, never read back from the physics
# server: get_collision_exceptions() errors once an excepted body has been freed.

const Contact := preload("res://src/movement/contact.gd")
const MARGIN := 0.25
const FALLBACK := 1.5
# A ball set down keeps this far from anything solid.
const BERTH := 0.25

# Finds the place beside a machine where there is room, as SafeReturn.place_beside does. The game gives it.
var finds_place := Callable()

var _ball: RigidBody3D
var _radius: float
# instance id -> {"body", "rid"}: the RID ends an exception whose body has been freed, which the
# physics server would otherwise keep.
var _held := {}
var _pending := {}
# Those let through only because they moved too fast. Whoever holds the body for a reason of its own takes it over.
var _lent := {}
var _query: PhysicsShapeQueryParameters3D


func _init(ball: RigidBody3D, radius: float) -> void:
	_ball = ball
	_radius = radius


func hold(body: PhysicsBody3D) -> void:
	_purge()
	var id := body.get_instance_id()
	_pending.erase(id)
	_lent.erase(id)
	if not _held.has(id):
		_ball.add_collision_exception_with(body)
		_held[id] = {"body": body, "rid": body.get_rid()}


# For a body held in the air: the ball goes through it, so it is no ground to stand or to slam on either.
func not_ground(body: PhysicsBody3D) -> void:
	_held[body.get_instance_id()]["air"] = true
	var _past: Variant = _ball.call("look_past", body.get_rid(), true)


func release(body) -> void:
	_purge()
	if not is_instance_valid(body):
		return
	var id: int = body.get_instance_id()
	if not _held.has(id) or _lent.has(id):
		return
	if clear_of(body):
		_end(id)
	elif not _pending.has(id):
		_pending[id] = 0.0


# Ends as soon as the two are clear, however long that takes: it never sets the ball aside. Asked from here, before any
# body moves, so it also holds for one that moves by itself and never looks for the ball.
func let_go(body: PhysicsBody3D) -> void:
	if _held.has(body.get_instance_id()):
		_pending[body.get_instance_id()] = -INF


func hold_until_clear(body: PhysicsBody3D) -> void:
	hold(body)
	let_go(body)


func lend(body: PhysicsBody3D) -> void:
	if not holding(body):
		hold(body)
		_lent[body.get_instance_id()] = true


# Only once it is clear of the ball, however long that takes: a solid that comes back on top of the ball throws it.
func take_back(body: PhysicsBody3D) -> void:
	if _lent.has(body.get_instance_id()) and clear_of(body):
		_end(body.get_instance_id())


# A large one is seen to stand in the ball, so it need not be clear of it, only not above it: there it would press the
# ball into the ground.
func take_back_large(body: PhysicsBody3D) -> void:
	if way_out_of(body).y >= 0.0:
		_end(body.get_instance_id())
	else:
		take_back(body)


func lent(body) -> bool:
	return is_instance_valid(body) and _lent.has(body.get_instance_id())


func holding(body) -> bool:
	return is_instance_valid(body) and _held.has(body.get_instance_id())


func releasing(body) -> bool:
	return is_instance_valid(body) and _pending.has(body.get_instance_id())


func step(delta: float) -> void:
	_purge()
	for id in _pending.keys():
		var body = _held[id]["body"]
		_pending[id] += delta
		if clear_of(body):
			_end(id)
		elif _pending[id] >= FALLBACK:
			_set_beside(body)
			_end(id)


func _purge() -> void:
	for id in _held.keys():
		if not is_instance_valid(_held[id]["body"]):
			_end(id)


func _end(id: int) -> void:
	var entry: Dictionary = _held[id]
	_held.erase(id)
	_pending.erase(id)
	_lent.erase(id)
	if is_instance_valid(entry["body"]) and entry["body"].has_method("ball_is_clear"):
		entry["body"].ball_is_clear()
	if is_instance_valid(_ball):
		if entry.has("air"):
			var _past: Variant = _ball.call("look_past", entry["rid"], false)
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
		# A pack's leader is a scaled body.
		var size: Vector3 = node.global_transform.basis.get_scale()
		if shape is CylinderShape3D or shape is CapsuleShape3D:
			var flat: float = Vector2(at.x - centre.x, at.z - centre.z).length()
			var above: float = absf(at.y - centre.y) - float(shape.get("height")) * 0.5 * size.y
			if flat <= shape.radius * size.x + _radius + MARGIN and above <= _radius + MARGIN:
				return false
		elif shape is SphereShape3D:
			if at.distance_to(centre) <= shape.radius * size.x + _radius + MARGIN:
				return false
		elif shape is BoxShape3D:
			# From the node, not from a query: the physics server still has a body that has just moved where it was.
			var half: Vector3 = shape.size * 0.5
			var inside: Vector3 = (node.global_transform.affine_inverse() * at).clamp(-half, half)
			if at.distance_to(node.global_transform * inside) <= _radius + MARGIN:
				return false
		elif _overlaps(body, node):
			return false
	return true


# Where the ball stands inside this body's own hull, the way out of it; zero while the two are apart, however near.
func way_out_of(body: PhysicsBody3D, more := 0.0) -> Vector3:
	if not body.is_inside_tree():
		return Vector3.ZERO
	var at := _ball.global_position
	for node in _shapes(body):
		var shape = node.shape
		var to: Transform3D = node.global_transform
		var inner: Vector3 = to.affine_inverse() * at
		var size: float = to.basis.get_scale().x
		var reach := _radius + more
		if shape is CapsuleShape3D or shape is SphereShape3D:
			var spine: float = shape.height * 0.5 - shape.radius if shape is CapsuleShape3D else 0.0
			inner = Vector3(0.0, clampf(inner.y, -spine, spine), 0.0)
			reach += shape.radius * size
		elif shape is CylinderShape3D:
			var flat := Vector2(inner.x, inner.z).limit_length(shape.radius)
			inner = Vector3(flat.x, clampf(inner.y, -shape.height * 0.5, shape.height * 0.5), flat.y)
		elif shape is BoxShape3D:
			inner = inner.clamp(-shape.size * 0.5, shape.size * 0.5)
		elif _overlaps(body, node, more):
			inner = Vector3.ZERO
			reach = INF
		else:
			continue
		var out: Vector3 = at - to * inner
		if out.length() <= reach:
			return out.normalized() if out.length() > 0.01 else Contact.normal_between(at, body.global_position)
	return Vector3.ZERO


func _overlaps(body: PhysicsBody3D, node: Dictionary, margin := MARGIN) -> bool:
	if not _ball.is_inside_tree():
		return false
	if _query == null:
		_query = PhysicsShapeQueryParameters3D.new()
		var sphere := SphereShape3D.new()
		_query.shape = sphere
	(_query.shape as SphereShape3D).radius = _radius + margin
	_query.transform = Transform3D(Basis.IDENTITY, _ball.global_position)
	_query.collision_mask = body.collision_layer
	_query.exclude = [_ball.get_rid()]
	for hit in _ball.get_world_3d().direct_space_state.intersect_shape(_query, 16):
		if hit["collider"] == body and body.shape_find_owner(int(hit["shape"])) == node.owner:
			return true
	return false


# Beside all of its shapes: a body of many parts has some far off its middle. In no rock and over no drop.
func _set_beside(body: PhysicsBody3D) -> void:
	var at := _ball.global_position
	var widest := 0.0
	var centre: Vector3 = body.global_position
	var parts: Array[Array] = []
	for node in _shapes(body):
		var shape = node.shape
		var reach: float
		if shape is CylinderShape3D or shape is CapsuleShape3D or shape is SphereShape3D:
			reach = shape.radius
		else:
			var box: AABB = shape.get_debug_mesh().get_aabb()
			reach = Vector2(box.size.x, box.size.z).length() * 0.5
		if reach > widest:
			widest = reach
			centre = node.global_transform.origin
		parts.append([node.global_transform.origin, reach])
	var out := Vector3(at.x - centre.x, 0.0, at.z - centre.z)
	if out.length() < 0.05:
		var v := _ball.linear_velocity
		out = Vector3(-v.x, 0.0, -v.z) if Vector2(v.x, v.z).length() > 0.1 else Vector3.BACK
	out = out.normalized()
	var far := 0.0
	for part in parts:
		far = maxf(far, out.dot(part[0] - centre) + part[1])
	out *= far + _radius + BERTH + MARGIN
	var wish := Vector3(centre.x + out.x, at.y, centre.z + out.z)
	var middle := Vector3(centre.x, at.y, centre.z)
	if finds_place.is_valid():
		wish = finds_place.call(_ball.get_world_3d().direct_space_state, at, wish, body, middle)
	_ball.teleport(wish, _ball.linear_velocity)
