extends Node3D

# Where a hunted pair sits on the ball, low at the back and level: the half that is held, and beside it
# a hole in the outline of the other. A half that arrives goes in along its hole, then the ring turns a
# quarter and holds it. A ball model may name the place with a node `pair_a`; AT stands in for it.

const Hunts := preload("res://src/build/hunts.gd")
const Parts := preload("res://src/build/parts.gd")
const PairShapes := preload("res://src/build/pair_shapes.gd")
const CraftedGear := preload("res://src/build/crafted_ball_gear.gd")
const Palette := preload("res://src/core/palette.gd")

const PLACE := "pair_a"
const AT := Vector3(-0.2, -0.57, 0.86)
# x stays right, the shapes' y points down and their thickness straight back.
const FACE := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
const BASE := Vector3(0.78, 0.12, 0.36)
const BASE_MIDDLE := 0.2
const PROUD := 0.07
const DROP_S := 0.12
const TURN_S := 0.2
const DROP_FROM := 0.7

static var _metals := {}

var _pair := ""
var _missing := -1
var _halves: Array[MeshInstance3D] = []
var _lock_left := 0.0
var _arriving: MeshInstance3D
var _level: Node3D


static func _reset() -> void:
	_metals.clear()


# The parts that still need a place of their own on the shell.
static func rest(parts: Array) -> Array:
	var pair_id := Hunts.shown(parts)
	if pair_id == "":
		return parts
	var left := parts.duplicate()
	for part_id in Hunts.halves(pair_id):
		left.erase(part_id)
	return left


# A part on its own, off the ball: its half of a pair, or the fitting any part has.
static func loose_view(part_id: String) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = "Loose_" + part_id
	var side := Hunts.side_of(part_id)
	if side >= 0:
		var outline := Hunts.outline(Hunts.pair_of(part_id))
		view.mesh = PairShapes.loose(outline, side)
		var edge := MeshInstance3D.new()
		edge.name = "DarkEdge"
		edge.mesh = PairShapes.loose_edge(outline, side)
		edge.material_override = _dark()
		edge.position.y = 0.25 * view.mesh.get_aabb().size.y
		view.add_child(edge)
	else:
		var d: Resource = Parts.def(part_id)
		view.mesh = CraftedGear.part_mesh(part_id, d.family if d != null else "stat")
	view.material_override = _metal(maxi(side, 0))
	return view


func _init() -> void:
	name = "PairSeat"
	transform = Transform3D(FACE, AT + Vector3.BACK * PROUD)
	# After the ball's level part has turned.
	process_priority = 100
	set_process(false)


func missing_side() -> int:
	return _missing


func pair_shown() -> String:
	return _pair


func locking() -> bool:
	return _lock_left > 0.0


func show_parts(parts: Array) -> void:
	var pair_id := Hunts.shown(parts)
	var gap := Hunts.side_of(Hunts.missing(pair_id, parts)) if pair_id != "" else -1
	if pair_id == _pair and gap == _missing:
		return
	var fills := _missing if pair_id == _pair and gap < 0 else -1
	_pair = pair_id
	_missing = gap
	_rebuild()
	if fills >= 0:
		_lock_left = DROP_S + TURN_S
		_arriving = _halves[fills]
		_lock(0.0)
	if is_inside_tree():
		_keep_level()


func _rebuild() -> void:
	set_process(_pair != "")
	_lock_left = 0.0
	_arriving = null
	_halves.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if _pair == "":
		return
	var outline := Hunts.outline(_pair)
	var base := BoxMesh.new()
	base.size = BASE
	_add(base, Palette.solid(Palette.CHARCOAL)).position = Vector3(BASE_MIDDLE, -BASE.y * 0.5, 0.0)
	for side in 2:
		if side == _missing:
			_add(PairShapes.hole_rim(outline, side), _metal(side))
			_add(PairShapes.hole(outline, side), _dark())
		else:
			_halves.append(_add(PairShapes.half(outline, side), _metal(side)))
	if _missing < 0:
		_halves[0].rotation.y = PI * 0.5


func _add(mesh: Mesh, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return view


func _process(delta: float) -> void:
	_keep_level()
	if _lock_left > 0.0:
		_lock(delta)


func _keep_level() -> void:
	if not is_instance_valid(_level) or not _level.is_inside_tree():
		_level = _find_level()
	if _level == null:
		return
	var turn := _level.global_basis.orthonormalized()
	if _level.name == PLACE:
		global_transform = Transform3D(turn * FACE, _level.global_position + turn * Vector3.BACK * PROUD)
	else:
		transform = Transform3D(_level.basis.orthonormalized() * FACE, _level.basis.orthonormalized() * (AT + Vector3.BACK * PROUD))


func _find_level() -> Node3D:
	var mount := get_parent()
	var named := mount.find_child(PLACE, true, false) as Node3D
	if named != null:
		return named
	var ring := mount.find_child("WeaponRing", true, false)
	return ring.get_parent() as Node3D if ring != null and ring.get_parent().get_parent() == mount else null


# In along the hole, then a quarter turn of the ring, whichever half came last.
func _lock(delta: float) -> void:
	_lock_left = maxf(0.0, _lock_left - delta)
	var spent := DROP_S + TURN_S - _lock_left
	var down := clampf(spent / DROP_S, 0.0, 1.0)
	var turned := clampf((spent - DROP_S) / TURN_S, 0.0, 1.0)
	_arriving.position.y = DROP_FROM * (1.0 - down * down)
	_halves[0].rotation.y = PI * 0.5 * (1.0 - pow(1.0 - turned, 3.0))


static func _metal(side: int) -> StandardMaterial3D:
	if not _metals.has(side):
		# A faint glow of its own colour keeps the outline readable on a guard that stands in shade.
		var mat := Palette.solid(Palette.COPPER if side == 0 else Palette.BRASS, 0.35, false)
		mat.metallic = 0.35
		mat.roughness = 0.4
		_metals[side] = mat
	return _metals[side]


static func _dark() -> StandardMaterial3D:
	if not _metals.has("dark"):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.BLACK
		mat.roughness = 1.0
		mat.metallic_specular = 0.0
		_metals["dark"] = mat
	return _metals["dark"]
