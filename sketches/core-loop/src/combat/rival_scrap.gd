extends MeshInstance3D

# A piece torn off a rogue: it flies the way it was hit, bounces, and stays lying there.

const DROP := 26.0
const BOUNCE := 0.35
const LIES_S := 60.0
const REST_SPEED := 1.5

var _way := Vector3.ZERO
var _turn := Vector3.ZERO
var _rest_height := 0.3
var _stands_up := false
var _terrain
var _age := 0.0


# `stands_up`: a thing with a base, which lands on it and stays upright. Anything else lies on its flattest side.
static func throw_off(root: Node, terrain, piece: Mesh, material: Material, from: Transform3D, way: Vector3, stands_up := false) -> Node3D:
	var made: MeshInstance3D = load("res://src/combat/rival_scrap.gd").new()
	made.mesh = piece
	made.material_override = material
	made._terrain = terrain
	made._way = way
	made._turn = Vector3(way.z, way.length() * 0.3, -way.x) * 0.4
	made._stands_up = stands_up
	made._rest_height = -piece.get_aabb().position.y if stands_up else piece.get_aabb().size[piece.get_aabb().get_shortest_axis_index()] * 0.5
	root.add_child(made)
	made.global_transform = from
	return made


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
	if _stands_up:
		global_basis = Basis(Vector3.UP, global_basis.get_euler().y)
		_turn = Vector3.ZERO
	if _way.length() < REST_SPEED:
		_way = Vector3.ZERO
