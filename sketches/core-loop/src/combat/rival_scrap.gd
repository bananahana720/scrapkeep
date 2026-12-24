extends MeshInstance3D

# A piece torn off a rogue: it flies the way it was hit, bounces, and stays lying there.

const DROP := 26.0
const BOUNCE := 0.35
const LIES_S := 60.0
const REST_SPEED := 1.5
# How fast a piece turns onto its flat side over its last bounces, and how far either side of it the ground's slope is read.
const FLAT_RAD_S := 7.0
const SLOPE_M := 0.5

var _way := Vector3.ZERO
var _turn := Vector3.ZERO
var _rest_height := 0.3
var _stands_up := false
# Its box, from its origin, and the axis through its thickness.
var _box := AABB()
var _thin := Vector3.UP
var _flattens := false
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
	made._rest_height = -piece.get_aabb().position.y
	made._box = piece.get_aabb()
	var thin := Vector3.ZERO
	thin[(made._box.size * from.basis.get_scale()).min_axis_index()] = 1.0
	made._thin = thin
	root.add_child(made)
	made.global_transform = from
	return made


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LIES_S:
		queue_free()
		return
	if _way == Vector3.ZERO and not _flattens:
		return
	if _way != Vector3.ZERO:
		_way.y -= DROP * delta
		global_position += _way * delta
		if _turn.length() > 0.1:
			global_rotate(_turn.normalized(), _turn.length() * delta)
	var ground := _ground_under()
	var flat_now := _flattens and _turn_flat(ground, delta)
	var over := _height_over(ground)
	if _way == Vector3.ZERO:
		# It lies still but not yet flat: it stays on the ground while it turns over.
		global_position.y -= over
		_flattens = not flat_now
		return
	if over > 0.0 or _way.y > 0.0:
		return
	global_position.y -= over
	_way = Vector3(_way.x * 0.6, -_way.y * BOUNCE, _way.z * 0.6)
	_turn *= 0.5
	if _stands_up:
		global_basis = Basis(Vector3.UP, global_basis.get_euler().y)
		_turn = Vector3.ZERO
	else:
		_flattens = true
		_turn = Vector3.ZERO
	if _way.length() < REST_SPEED:
		_way = Vector3.ZERO


# Which way the ground under its middle faces. Too steep to lie on counts as level.
func _ground_under() -> Vector3:
	var at := global_transform * _box.get_center()
	var faces := Vector3(_terrain.height(at.x - SLOPE_M, at.z) - _terrain.height(at.x + SLOPE_M, at.z), SLOPE_M * 2.0,
		_terrain.height(at.x, at.z - SLOPE_M) - _terrain.height(at.x, at.z + SLOPE_M)).normalized()
	return faces if faces.y > 0.6 and not _stands_up else Vector3.UP


# How far straight up its lowest corner is over the ground, below nothing when it is in it. A thing with a base
# is measured by its base.
func _height_over(ground: Vector3) -> float:
	if _stands_up:
		return global_position.y - _terrain.height(global_position.x, global_position.z) - _rest_height
	var at := global_transform * _box.get_center()
	var half := 0.0
	for i in 3:
		half += absf(global_basis[i].dot(ground)) * _box.size[i] * 0.5
	return at.y - _terrain.height(at.x, at.z) - half / ground.y


# Turns it about its middle towards lying flat on that ground. True once it lies so.
func _turn_flat(ground: Vector3, delta: float) -> bool:
	var up := (global_basis * _thin).normalized()
	if up.dot(ground) < 0.0:
		up = -up
	var angle := up.angle_to(ground)
	var axis := up.cross(ground)
	if axis.length_squared() < 0.000001:
		return true
	var middle := global_transform * _box.get_center()
	global_rotate(axis.normalized(), minf(angle, FLAT_RAD_S * delta))
	global_position += middle - global_transform * _box.get_center()
	return angle <= FLAT_RAD_S * delta
