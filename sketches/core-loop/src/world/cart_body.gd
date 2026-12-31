extends AnimatableBody3D
# The cart of a crew (stokers.gd), solid for machines. It has a layer to itself that only machines close to it are told to meet:
# the ball has its own way of meeting the cart, and no line and no lens ever finds this body.

const LAYER := 10
# A machine this near is told, one farther off no longer.
const NEAR_M := 14.0
# A machine that stands still does not slide out of the way of a cart that comes. The cart puts it aside, as it does a ball.
const PUSH := 12.0
const PUSH_REST_S := 0.4
const MOVES := 1.5

var _half: Vector3
var _last := Vector3.INF
var _told := {}
var _rest := {}


func _init(size: Array = [2.0, 2.0, 3.0]) -> void:
	sync_to_physics = false
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(LAYER, true)
	_half = Vector3(size[0], size[1], size[2]) * 0.5
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = _half * 2.0
	shape.shape = box
	shape.position.y = _half.y
	add_child(shape)


# Where the cart is this tick, and which way it points, as the crew has it.
func carry(delta: float, at: Vector3, way: Vector3) -> void:
	transform = Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), at)
	var moved := at - _last if _last.is_finite() else Vector3.ZERO
	_last = at
	for id: int in _rest.keys():
		_rest[id] -= delta
		if _rest[id] <= 0.0:
			var _rested := _rest.erase(id)
	if not is_inside_tree():
		return
	var goes := Vector3(moved.x, 0.0, moved.z) / maxf(delta, 0.0001)
	for machine in get_tree().get_nodes_in_group("enemy"):
		if machine is CharacterBody3D:
			_tell(machine)
			if goes.length() > MOVES:
				_put_aside(machine, goes)


func _tell(machine: CharacterBody3D) -> void:
	var id := machine.get_instance_id()
	var near := machine.global_position.distance_squared_to(global_position) < NEAR_M * NEAR_M
	if near and machine.collision_mask != 0:
		machine.set_collision_mask_value(LAYER, true)
		_told[id] = true
	elif not near and _told.has(id):
		machine.set_collision_mask_value(LAYER, false)
		var _was := _told.erase(id)


func _put_aside(machine: CharacterBody3D, goes: Vector3) -> void:
	var id := machine.get_instance_id()
	if not _told.has(id) or _rest.has(id) or not machine.has_method("knock"):
		return
	var here := to_local(machine.global_position)
	var wide: float = machine.get("radius") if machine.get("radius") != null else 1.0
	var tall: float = machine.get("half_height") if machine.get("half_height") != null else 1.0
	var gap := Vector2(here.x - clampf(here.x, -_half.x, _half.x), here.z - clampf(here.z, -_half.z, _half.z))
	var off := machine.global_position - global_position
	if here.y - tall > _half.y * 2.0 or gap.length() > wide + 0.3 or off.dot(goes) <= 0.0:
		return
	_rest[id] = PUSH_REST_S
	var right := goes.normalized().cross(Vector3.UP)
	machine.call("knock", right * (1.0 if off.dot(right) >= 0.0 else -1.0) + goes.normalized() * 0.3, PUSH)
