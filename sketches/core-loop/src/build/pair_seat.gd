extends Node3D

# Where a hunted pair sits on the ball, low at the back and level: the half that is held, and beside it
# a hole in the outline of the other. A half that arrives goes in along its hole, then the ring turns a
# quarter and holds it: the pair's outline flies in from beside the ball meanwhile. It stays round the pair, which
# burns brighter, until the first hit has spent that. A ball model may name the place with a node `pair_a`; AT
# stands in for it.

const Hunts := preload("res://src/build/hunts.gd")
const Parts := preload("res://src/build/parts.gd")
const PairShapes := preload("res://src/build/pair_shapes.gd")
const Accretion := preload("res://src/build/accretion.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const CraftedGear := preload("res://src/build/crafted_ball_gear.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")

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
# The outline starts half a ball wide and clear of the ball as the camera sees it, so it hides neither the
# ball nor the pilot, and above the seat so the ground cuts none of it off.
const LINE_WIDE := Tuning.RADIUS
const LINE_GAP := 0.3
const LINE_UP := 0.2
const LINE_OVER := 0.02
const GLOW := 0.35
# Off the ball it is seen from far and often from its shaded side.
const LOOSE_GLOW := 0.75
const RIM_M := 0.03
const DASHES := 6
const DASH_RADIUS := 0.17
const DASH_STEP_M := 0.75
const DASH_LONG_M := 0.5
const CHARGED_GLOW := 0.9

static var _metals := {}

var _pair := ""
var _missing := -1
var _halves: Array[MeshInstance3D] = []
var _lock_left := 0.0
var _arriving: MeshInstance3D
var _line: MeshInstance3D
var _line_side := 1.0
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


# A loose part on its way to the ball: in its own paint, with a dark rim, and dashes along the way it has come, in the
# colour that answers at the ball. Drawn at `size` and placed with fly_at.
static func flying_view(part_id: String, size := 1.0) -> MeshInstance3D:
	var view := loose_view(part_id)
	var d: Resource = Parts.def(part_id)
	if Hunts.side_of(part_id) < 0:
		view.material_override = _paint(Accretion.TAG_COLORS.get(d.tags[0], Color.WHITE) if d != null and not d.tags.is_empty() else Color.WHITE)
	view.material_overlay = _rim(RIM_M / size)
	var dash := CylinderMesh.new()
	dash.top_radius = 1.0
	dash.bottom_radius = 0.7
	dash.height = 1.0
	dash.radial_segments = 8
	dash.rings = 1
	for i in DASHES:
		var one := MeshInstance3D.new()
		one.name = "Dash%d" % i
		one.top_level = true
		one.mesh = dash
		one.material_override = _glowing(RewardGates.rarity_color(String(d.rarity) if d != null else "common"))
		view.add_child(one)
	return view


# Puts a flying part at the end of `path`, the places it has passed. `left` is how much of its dashes still shows,
# 0 to 1; they go out from the far end.
static func fly_at(view: MeshInstance3D, turn: Basis, path: Array[Vector3], left := 1.0) -> void:
	view.global_transform = Transform3D(turn, path[-1])
	var whole := 0.0
	for i in range(1, path.size()):
		whole += path[i].distance_to(path[i - 1])
	var shown := minf(whole, DASHES * DASH_STEP_M) * left
	for i in DASHES:
		var dash := view.get_node("Dash%d" % i) as MeshInstance3D
		var far := (i + 1) * DASH_STEP_M
		dash.visible = far <= shown
		if not dash.visible:
			continue
		var head := _back_along(path, far - DASH_LONG_M)
		var tail := _back_along(path, far)
		var way := head - tail
		if way.length() < 0.01:
			dash.visible = false
			continue
		var along := way.normalized()
		var across := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		var wide := DASH_RADIUS * (1.0 - 0.7 * i / DASHES)
		dash.global_transform = Transform3D(Basis(across * wide, way, across.cross(along) * wide), (head + tail) * 0.5)


static func _back_along(path: Array[Vector3], metres: float) -> Vector3:
	for i in range(path.size() - 1, 0, -1):
		var step := path[i].distance_to(path[i - 1])
		if metres <= step and step > 0.0:
			return path[i].lerp(path[i - 1], metres / step)
		metres -= step
	return path[0]


# The part has reached the ball: only its dashes are still drawn.
static func land(view: MeshInstance3D) -> void:
	view.mesh = null
	if view.has_node("DarkEdge"):
		view.get_node("DarkEdge").hide()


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
	charge(false)
	_lock_left = DROP_S + TURN_S
	_arriving = _halves[Hunts.side_of(part_id)]
	if is_inside_tree() and not MotionPrefs.reduced_motion:
		_line = MeshInstance3D.new()
		_line.mesh = PairShapes.closed_line(Hunts.outline(_pair))
		_line.set_surface_override_material(0, _metal("line"))
		_line.set_surface_override_material(1, _dark())
		_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_line)
		_line_side = -1.0 if (global_position - _ball()).dot(_view().x) < 0.0 else 1.0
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
		_fly_line(in_by * in_by)
	if _lock_left == 0.0:
		closed.emit(_pair)


# 0 beside the ball, 1 round the pair.
func _fly_line(way: float) -> void:
	var box := _line.mesh.get_aabb()
	var middle := box.get_center()
	var size := lerpf(LINE_WIDE / box.size.x, 1.0, way)
	var view := _view()
	var beside := _ball() + view.x * _line_side * (Tuning.RADIUS + LINE_GAP + LINE_WIDE * 0.5) + view.z * Tuning.RADIUS + Vector3.UP * LINE_UP
	_line.scale = Vector3.ONE * size
	_line.position = to_local(beside).lerp(middle + Vector3.UP * (PairShapes.THICK[1] + LINE_OVER), way) - middle * size


func _ball() -> Vector3:
	return (get_parent() as Node3D).global_position


func _view() -> Basis:
	var cam := get_viewport().get_camera_3d()
	return cam.global_basis if cam != null else (get_parent() as Node3D).global_basis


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


static func _paint(tint: Color) -> StandardMaterial3D:
	var kind := "paint:" + tint.to_html()
	if not _metals.has(kind):
		var mat := Palette.solid(tint, GLOW, false)
		mat.vertex_color_use_as_albedo = true
		mat.metallic = 0.2
		mat.roughness = 0.45
		_metals[kind] = mat
	return _metals[kind]


static func _glowing(color: Color) -> StandardMaterial3D:
	var kind := "band:" + color.to_html()
	if not _metals.has(kind):
		_metals[kind] = Palette.solid(color, CHARGED_GLOW, false)
	return _metals[kind]


static func _rim(wide: float) -> StandardMaterial3D:
	var kind := "rim:%.4f" % wide
	if not _metals.has(kind):
		var mat := Palette.solid(Color.BLACK, 0.0, false)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_FRONT
		mat.grow = true
		mat.grow_amount = wide
		_metals[kind] = mat
	return _metals[kind]


static func _dark() -> StandardMaterial3D:
	if not _metals.has("dark"):
		var mat := Palette.solid(Color.BLACK)
		mat.roughness = 1.0
		mat.metallic_specular = 0.0
		_metals["dark"] = mat
	return _metals["dark"]
