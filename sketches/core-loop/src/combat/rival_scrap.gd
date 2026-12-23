extends MeshInstance3D

# A piece torn off a rogue: it flies the way it was hit, bounces, and stays lying there.

const DROP := 26.0
const BOUNCE := 0.35
const LIES_S := 60.0
const REST_SPEED := 1.5

var _way := Vector3.ZERO
var _turn := Vector3.ZERO
var _rest_height := 0.3
var _terrain
var _age := 0.0


static func throw_off(root: Node, terrain, piece: Mesh, material: Material, from: Transform3D, way: Vector3) -> Node3D:
	var made: MeshInstance3D = load("res://src/combat/rival_scrap.gd").new()
	made.mesh = piece
	made.material_override = material
	made._terrain = terrain
	made._way = way
	made._turn = Vector3(way.z, way.length() * 0.3, -way.x) * 0.4
	made._rest_height = piece.get_aabb().size[piece.get_aabb().get_shortest_axis_index()] * 0.5
	root.add_child(made)
	made.global_transform = from
	return made


# Something rolled through it: it hops that way and comes to lie again.
func hop(way: Vector3) -> void:
	_way = way
	_turn = Vector3(way.z, way.length() * 0.3, -way.x) * 0.4


# It has come to lie: what still rolls downhill is not where it will be.
func lies() -> bool:
	return _way == Vector3.ZERO


func step_sim(delta: float) -> void:
	_physics_process(delta)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LIES_S:
		queue_free()
		return
	if _way == Vector3.ZERO:
		return
	_way.y -= DROP * delta
	global_position += _way * delta
	if _turn.length() > 0.1:
		global_rotate(_turn.normalized(), _turn.length() * delta)
	var floor_y: float = _terrain.height(global_position.x, global_position.z) + _rest_height
	if global_position.y > floor_y or _way.y > 0.0:
		return
	global_position.y = floor_y
	_way = Vector3(_way.x * 0.6, -_way.y * BOUNCE, _way.z * 0.6)
	_turn *= 0.5
	if _way.length() < REST_SPEED:
		_way = Vector3.ZERO
