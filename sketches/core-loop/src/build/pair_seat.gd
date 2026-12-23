extends Node3D

# Where a hunted pair sits on the ball, low at the back and level: the half that is held, and beside it
# a hole in the outline of the other. A half that arrives goes in along its hole, then the ring turns a
# quarter and holds it: the pair's outline closes in on the seat meanwhile. It stays round the pair, which
# burns brighter, until the first hit has spent that. A ball model may name the place with a node `pair_a`; AT
# stands in for it.

const Hunts := preload("res://src/build/hunts.gd")
const Parts := preload("res://src/build/parts.gd")
const PairShapes := preload("res://src/build/pair_shapes.gd")
const CraftedGear := preload("res://src/build/crafted_ball_gear.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# The turn is over and both halves hold: once for each half that came in.
signal closed(pair_id: String)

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
# The outline starts this much larger, above the seat so the ground cuts none of it off.
const LINE_FROM := 3.6
const LINE_UP := 0.8
const LINE_BACK := 0.5
const LINE_OVER := 0.02
const PAIR_MIDDLE := 0.19
const GLOW := 0.35
# Off the ball it is seen from far and often from its shaded side.
const LOOSE_GLOW := 0.75
const CHARGED_GLOW := 0.9

static var _metals := {}

var _pair := ""
var _missing := -1
var _halves: Array[MeshInstance3D] = []
var _lock_left := 0.0
var _arriving: MeshInstance3D
var _line: MeshInstance3D
var _charged := false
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
	view.material_override = _metal("loose%d" % maxi(side, 0))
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
	_pair = pair_id
	_missing = gap
	_charged = false
	_rebuild()
	if is_inside_tree():
		_keep_level()


# The half that closes its pair goes in: show_parts, but seen to happen. False if another pair sits here.
func take_in(part_id: String, parts: Array) -> bool:
	show_parts(parts)
	if _missing >= 0 or _pair != Hunts.pair_of(part_id):
		return false
	_drop_line()
	_lock_left = DROP_S + TURN_S
	_arriving = _halves[Hunts.side_of(part_id)]
	if not MotionPrefs.reduced_motion:
		_line = MeshInstance3D.new()
		_line.mesh = PairShapes.closed_line(Hunts.outline(_pair))
		_line.set_surface_override_material(0, _metal("line"))
		_line.set_surface_override_material(1, _dark())
		_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_line)
	_lock(0.0)
	return true


# Burning steadily: the next hit is the big one.
func charge(on: bool) -> void:
	if _halves.size() < 2:
		return
	_charged = on
	if not on:
		_drop_line()
	for side in _halves.size():
		_halves[side].material_override = _metal(("charged%d" if _charged else "%d") % side)


func charged() -> bool:
	return _charged


func _drop_line() -> void:
	if _line != null:
		_line.queue_free()
		_line = null


func _rebuild() -> void:
	set_process(_pair != "")
	_lock_left = 0.0
	_arriving = null
	_line = null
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
			_add(PairShapes.hole_rim(outline, side), _metal(str(side)))
			_add(PairShapes.hole(outline, side), _dark())
		else:
			_halves.append(_add(PairShapes.half(outline, side), _metal(str(side))))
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
	var in_by := spent / (DROP_S + TURN_S)
	if _line != null:
		var size := lerpf(LINE_FROM, 1.0, in_by * in_by)
		_line.scale = Vector3.ONE * size
		_line.position = Vector3(-PAIR_MIDDLE * (size - 1.0), lerpf(LINE_BACK, PairShapes.THICK[1] + LINE_OVER, in_by), -LINE_UP * (1.0 - in_by * in_by))
	if _lock_left == 0.0:
		closed.emit(_pair)


# "0" and "1" for the halves, the same with "charged" or "loose" before it, "line" for the closing outline.
static func _metal(kind: String) -> StandardMaterial3D:
	if not _metals.has(kind):
		# A faint glow of its own colour keeps the outline readable in shade.
		var color := Palette.LEDGER_CREAM if kind == "line" else (Palette.COPPER if kind.ends_with("0") else Palette.BRASS)
		var mat := Palette.solid(color, GLOW if kind.length() == 1 else (LOOSE_GLOW if kind.begins_with("loose") else CHARGED_GLOW), false)
		mat.metallic = 0.35
		mat.roughness = 0.4
		_metals[kind] = mat
	return _metals[kind]


static func _dark() -> StandardMaterial3D:
	if not _metals.has("dark"):
		var mat := Palette.solid(Color.BLACK)
		mat.roughness = 1.0
		mat.metallic_specular = 0.0
		_metals["dark"] = mat
	return _metals["dark"]
