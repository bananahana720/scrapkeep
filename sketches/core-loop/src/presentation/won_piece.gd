extends Node3D

# The piece a ball breaks off a Warden it flies past. The ball loses no speed on him and he may be out of the picture, so
# the piece shows the player that it was their blow: it flies on with the ball from where they met, into the picture and
# beside the ball, rolls there and drops back. Only drawn: it touches neither the ball nor the camera.

const WardenIron := preload("res://src/presentation/warden_iron.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const Ball := preload("res://src/movement/player_ball.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# After the ball and the lens have taken their places for this picture.
const AFTER_LENS := 120
# Gone before it comes down to the marks on the floor.
const LASTS_S := 0.6
# So soon it is beside the ball.
const COMES_S := 0.12
# From the ball, as the lens looked at the break: aside, up and ahead. High enough to stand against the walls and not on the
# floor, and so little ahead that he does not hide it.
const BESIDE_M := Vector3(6.0, 3.5, 1.5)
# It comes off at the ball's side and never between the ball and the lens.
const OFF_BALL_M := 3.4
# From there it goes on ahead and falls.
const AHEAD_MPS := 9.0
const FALLS := 4.0
const SHRINKS_S := 0.2
# It leaves as pale cream as he stands there when he is struck, holds that for a moment and cools down to his bare plates.
const HOLDS_S := 0.1
const COOLS_S := 0.5
const STRUCK := Color(2.4, 1.85, 1.2)
const GLOWS := 1.0
# It shows its outside to the lens, stands on end so that it stays off the ball, and rolls on from there.
const STANDS := 1.2
const ROLLS := 2.6
# The plate that holds its cells together: how far in, how tall, how thick, and how far its torn ends run out by height.
const PLATE_IN := 0.92
const PLATE_TALL_M := 1.3
const PLATE_THICK_M := 0.35
const PLATE_ENDS := [0.05, 0.2, 0.08, 0.26]
const PLATE_STEPS := 10
# How stiffly the place it flies beside follows the ball: a bounce of the ball is no jerk of the piece.
const FOLLOWS := 9.0
# A break is seen where they met, and never further off than this.
const FROM_MOST_M := 6.0
const OVER_FLOOR_M := 2.5

var _ball: Ball
# The floor's height at x and z.
var _floor_at: Callable
var _view: MeshInstance3D
var _coat: BaseMaterial3D
var _lamps := {}
var _faces := 0.0
var _age := 0.0
var _from := Vector3.ZERO
var _aside := Vector3.RIGHT
var _ahead := Vector3.FORWARD
var _anchor := Vector3.ZERO
var _travel := Vector3.ZERO


# The part of a body that hangs on `bones`, as a mesh of its own about its middle. With `cells`, the places of what it was
# made of round the body's axis, a torn plate holds them together. `coat` is worn in place of the paint `over`. The plate
# is of zinc or of iron, as his.
static func cut(view: MeshInstance3D, skel: Skeleton3D, bones: Array, cells := PackedVector3Array(), over: Material = null, coat: Material = null, zinc := true) -> ArrayMesh:
	var out := ArrayMesh.new()
	var source := view.mesh as ArrayMesh
	var held := {}
	for bind in view.skin.get_bind_count():
		var bone := String(view.skin.get_bind_name(bind))
		if bone.is_empty():
			bone = skel.get_bone_name(view.skin.get_bind_bone(bind))
		held[bind] = bone in bones
	var found: Array[Array] = []
	var box := AABB()
	for surface in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		@warning_ignore("integer_division")
		var each: int = joints.size() / points.size()
		var kept := PackedInt32Array()
		for i in range(0, index.size(), 3):
			var most := index[i] * each
			for k in range(most + 1, index[i] * each + each):
				if weights[k] > weights[most]:
					most = k
			if held[joints[most]]:
				kept.append_array(index.slice(i, i + 3))
		if kept.is_empty():
			continue
		for i in kept:
			box = box.expand(points[i]) if box.has_volume() else AABB(points[i], Vector3.ONE * 0.001)
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		_keep_only(arrays, kept)
		var format: int = source.surface_get_format(surface)
		format &= Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		var paint := view.get_active_material(surface)
		found.append([arrays, coat if paint == over and coat != null else paint, format])
	if cells.size() > 1:
		var plate := _plate(cells, WardenIron.ZINC_PLATE if zinc else WardenIron.PLATE, WardenIron.ZINC_STEEL if zinc else WardenIron.STEEL)
		for point: Vector3 in plate[Mesh.ARRAY_VERTEX]:
			box = box.expand(point)
		found.append([plate, coat if coat != null else over, 0])
	for row in found:
		var points: PackedVector3Array = row[0][Mesh.ARRAY_VERTEX]
		for i in points.size():
			points[i] -= box.get_center()
		row[0][Mesh.ARRAY_VERTEX] = points
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, row[0], [], {}, row[2])
		out.surface_set_material(out.get_surface_count() - 1, row[1])
	return out


# Without the points no triangle of `index` uses: they would count in its size and in where it thins before the lens.
static func _keep_only(arrays: Array, index: PackedInt32Array) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var to := {}
	var order := PackedInt32Array()
	var moved := PackedInt32Array()
	for i in index:
		if not to.has(i):
			to[i] = order.size()
			var _grown := order.append(i)
		var place: int = to[i]
		var _more := moved.append(place)
	for slot in Mesh.ARRAY_INDEX:
		if arrays[slot] != null:
			arrays[slot] = _picked(arrays[slot], order, points.size())
	arrays[Mesh.ARRAY_INDEX] = moved


# Of a packed list with so many entries for each of `count` points, those of the points in `order`.
static func _picked(list: Variant, order: PackedInt32Array, count: int) -> Variant:
	var had: Array = Array(list)
	@warning_ignore("integer_division")
	var each := had.size() / count
	var out := []
	for i in order:
		for k in each:
			out.append(had[i * each + k])
	return type_convert(out, typeof(list))


# A bent plate through the cells, torn at both ends. Its faces wear `plate` and its torn edges `steel`.
static func _plate(cells: PackedVector3Array, plate: Color, steel: Color) -> Array:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first := cells[0]
	var middle := 0.0
	var reach := 0.0
	var tall := 0.0
	var turn := 0.0
	for cell in cells:
		var here := first.slide(Vector3.UP).signed_angle_to(cell.slide(Vector3.UP), Vector3.UP)
		turn += wrapf(here - turn, -PI, PI)
		reach += cell.slide(Vector3.UP).length() / cells.size()
		tall += cell.y / cells.size()
	middle = turn * 0.5
	var spot := func(row: int, step: int, inside: bool) -> Vector3:
		var share := step * 2.0 / PLATE_STEPS - 1.0
		var half: float = absf(turn) * 0.5 + PLATE_ENDS[row if share > 0.0 else PLATE_ENDS.size() - 1 - row]
		var out := first.slide(Vector3.UP).normalized().rotated(Vector3.UP, middle + share * half)
		var up := tall + PLATE_TALL_M * (float(row) / (PLATE_ENDS.size() - 1) - 0.5)
		return out * (reach * PLATE_IN - (PLATE_THICK_M if inside else 0.0)) + Vector3.UP * up
	var rows := PLATE_ENDS.size() - 1
	for row in rows:
		for step in PLATE_STEPS:
			_patch(tool, [spot.call(row, step, false), spot.call(row, step + 1, false), spot.call(row + 1, step + 1, false), spot.call(row + 1, step, false)], plate)
			_patch(tool, [spot.call(row, step + 1, true), spot.call(row, step, true), spot.call(row + 1, step, true), spot.call(row + 1, step + 1, true)], plate)
		_patch(tool, [spot.call(row, 0, true), spot.call(row, 0, false), spot.call(row + 1, 0, false), spot.call(row + 1, 0, true)], steel)
		_patch(tool, [spot.call(row, PLATE_STEPS, false), spot.call(row, PLATE_STEPS, true), spot.call(row + 1, PLATE_STEPS, true), spot.call(row + 1, PLATE_STEPS, false)], steel)
	for step in PLATE_STEPS:
		_patch(tool, [spot.call(0, step, true), spot.call(0, step + 1, true), spot.call(0, step + 1, false), spot.call(0, step, false)], steel)
		_patch(tool, [spot.call(rows, step, false), spot.call(rows, step + 1, false), spot.call(rows, step + 1, true), spot.call(rows, step, true)], steel)
	tool.index()
	tool.generate_tangents()
	return tool.commit_to_arrays()


# Four corners, against the clock as seen from outside.
static func _patch(tool: SurfaceTool, corners: PackedVector3Array, colour: Color) -> void:
	var out := (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
	for i: int in [0, 2, 1, 0, 3, 2]:
		var at := corners[i]
		tool.set_normal(out)
		tool.set_color(colour)
		tool.set_uv(Vector2(at.x + at.z, at.y) / WardenIron.TILE_M)
		tool.set_uv2(Vector2(0.5, 0.5))
		tool.add_vertex(at)


# His paint as a loose piece wears it: one of its own that thins before the lens, ready before the first piece flies.
static func coat_of(paint: BaseMaterial3D, size: float) -> BaseMaterial3D:
	var coat := paint.duplicate() as BaseMaterial3D
	var more := LoosePaint.clearance(size)
	coat.next_pass = LoosePaint.of(paint.next_pass, more)
	LoosePaint.own(coat, more)
	return coat


static func view_of(mesh: Mesh) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


# A hidden twin of a piece that will fly. Whatever stands in the stage while it loads is made ready by the driver behind the
# cover. It hangs beside his body and not in it: he dresses all that is in it, and would light the twin in place of himself.
static func stand_ready(mesh: Mesh, warden: Node3D) -> void:
	var twin := view_of(mesh)
	twin.name = "LooseTwin"
	twin.visible = false
	warden.add_child(twin)


# `lamps`: his own paint and the copy of it on the piece. `at` is where the ball met him, `out` the way the piece looked on him.
func fly(mesh: Mesh, coat: BaseMaterial3D, lamps: Dictionary, out: Vector3, ball: Ball, at: Vector3, lens: Camera3D, floor_at: Callable) -> void:
	name = "WonPiece"
	process_priority = AFTER_LENS
	_ball = ball
	_floor_at = floor_at
	_view = view_of(mesh)
	add_child(_view)
	LoosePaint.wear(_view)
	_anchor = ball.shown_position()
	_travel = ball.body().linear_velocity
	_coat = coat
	_lamps = lamps
	_faces = -atan2(out.x, out.z)
	_from = (at - _anchor).limit_length(FROM_MOST_M)
	_ahead = (-lens.global_basis.z).slide(Vector3.UP).normalized()
	_aside = _ahead.cross(Vector3.UP)
	if _from.dot(_aside) < 0.0:
		_aside = -_aside
	_from += _aside * maxf(0.0, OFF_BALL_M - _from.dot(_aside)) - _ahead * minf(0.0, _from.dot(_ahead))
	_place()


func _process(delta: float) -> void:
	_age += delta
	if _age >= LASTS_S or not is_instance_valid(_ball):
		queue_free()
		return
	_travel = _travel.lerp(_ball.body().linear_velocity, 1.0 - exp(-FOLLOWS * delta))
	_anchor += _travel * delta
	_anchor = _anchor.lerp(_ball.shown_position(), 1.0 - exp(-FOLLOWS * delta))
	_place()


func _place() -> void:
	var beside := _aside * BESIDE_M.x + Vector3.UP * BESIDE_M.y + _ahead * BESIDE_M.z
	var share := 1.0 - pow(1.0 - clampf(_age / COMES_S, 0.0, 1.0), 2.0)
	var on := maxf(0.0, _age - COMES_S)
	var at := _anchor + _from.lerp(beside, share) + _ahead * AHEAD_MPS * on + Vector3.DOWN * FALLS * on * on
	if _floor_at.is_valid():
		var low: float = _floor_at.call(at.x, at.z)
		at.y = maxf(at.y, low + OVER_FLOOR_M)
	global_position = at
	var roll := STANDS + (0.0 if MotionPrefs.reduced_motion else ROLLS * _age)
	_view.basis = Basis(Vector3.BACK, roll) * Basis(Vector3.UP, _faces)
	# Its lamps shine as his do beside it: his guard and the setting for reduced flashes change them.
	for lamp: StandardMaterial3D in _lamps:
		var copy: StandardMaterial3D = _lamps[lamp]
		copy.albedo_color = lamp.albedo_color
		copy.emission = lamp.emission
		var _set := FlashGuard.set_emission(copy, lamp.emission_energy_multiplier, lamp.emission_energy_multiplier)
	var hot := 1.0 - smoothstep(HOLDS_S, COOLS_S, _age)
	_coat.albedo_color = Color.WHITE.lerp(STRUCK, FlashGuard.whiten(hot))
	_coat.emission_energy_multiplier = FlashGuard.info(hot * GLOWS)
	basis = Basis.looking_at(_ahead)
	scale = Vector3.ONE * maxf(0.01, minf(1.0, (LASTS_S - _age) / SHRINKS_S))
