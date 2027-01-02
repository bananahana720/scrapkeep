extends MultiMeshInstance3D

# One step of detail of one kind of plant, only as much of it as stands round the camera.
# The shader hands each plant from step to step and drops what is out of reach, but by then the card has worked all its
# vertices. So whatever this step can not show is never handed over: one draw, however large the park is.

const FADE_M := 4.0		# as Flora's: the step before it goes across these
const SWAY_M := 1.0		# how far the wind and a ball bend a plant out of its mesh
# A share of its reach: the camera may go the first before the plants round it are gathered again, and they are kept in
# squares of the second. Both are drawn beyond what the step shows, so they are small where the plants are dear.
const MOVE_SHARE := 0.07
const CELL_SHARE := 0.15
const STRIDE := 12

# A camera that draws the park beside the player's own joins this group, or the plants round it are missing.
const EYES := &"plant_eyes"

# Metres from the camera, as in flora.gdshaderinc.
var _band: Vector2
var _cell_m: float
var _move_m: float
var _rows: Dictionary[Vector2i, PackedFloat32Array] = {}
var _boxes: Dictionary[Vector2i, AABB] = {}
var _from := PackedVector3Array()
var _mesh_m: float	# how far the mesh stands out from its foot
var _crown_m := 0.0	# and the largest plant here


func _init(mesh: Mesh, from_m: float, to_m: float) -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	_band = Vector2(from_m, to_m)
	var size := mesh.get_aabb()
	_mesh_m = size.position.abs().max(size.end.abs()).length()
	_cell_m = to_m * CELL_SHARE
	_move_m = to_m * MOVE_SHARE
	# A place in the batch holds another plant after each gathering, so nothing may slide between two of them.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _enter_tree() -> void:
	var _error := RenderingServer.frame_pre_draw.connect(_before_draw)


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_before_draw)


func _before_draw() -> void:
	if not is_visible_in_tree():
		return
	var eyes := PackedVector3Array()
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var _own := eyes.append(to_local(camera.global_position))
	for other: Camera3D in get_tree().get_nodes_in_group(EYES):
		var _more := eyes.append(to_local(other.global_position))
	look_from(eyes)


# Puts a plant there and says where its place is kept.
func put(foot: Transform3D) -> Vector3i:
	var key := Vector2i((Vector2(foot.origin.x, foot.origin.z) / _cell_m).floor())
	var rows: PackedFloat32Array = _rows.get(key, PackedFloat32Array())
	rows.append_array(_row(foot))
	_rows[key] = rows
	if not _boxes.has(key):
		_boxes[key] = AABB(foot.origin, Vector3.ZERO)
	_hold_in_box(key, foot)
	@warning_ignore("integer_division")
	return Vector3i(key.x, key.y, rows.size() / STRIDE - 1)


func _hold_in_box(key: Vector2i, foot: Transform3D) -> void:
	_boxes[key] = _boxes[key].expand(foot.origin)
	var size := foot.basis.get_scale()
	_crown_m = maxf(_crown_m, _mesh_m * size[size.max_axis_index()])
	_from.clear()


# Every plant it keeps, near or not, STRIDE numbers each.
func plants() -> PackedFloat32Array:
	var all := PackedFloat32Array()
	for rows: PackedFloat32Array in _rows.values():
		all.append_array(rows)
	return all


func move(place: Vector3i, to: Transform3D) -> void:
	var key := Vector2i(place.x, place.y)
	var rows := _rows[key]
	var row := _row(to)
	for i in STRIDE:
		rows[place.z * STRIDE + i] = row[i]
	_rows[key] = rows
	_hold_in_box(key, to)


# Each step of detail holds this many times as far.
func hold(by: float) -> void:
	_band *= by
	_move_m *= by
	_from.clear()


func look_from(eyes: PackedVector3Array) -> void:
	if not _moved(eyes):
		return
	_from = eyes.duplicate()
	var found := PackedFloat32Array()
	var box := AABB()
	var far := _band.y + _move_m
	for i in eyes.size():
		var at := Vector2(eyes[i].x, eyes[i].z)
		var first := Vector2i(((at - Vector2.ONE * far) / _cell_m).floor())
		var last := Vector2i(((at + Vector2.ONE * far) / _cell_m).floor())
		for x in range(first.x, last.x + 1):
			for z in range(first.y, last.y + 1):
				var key := Vector2i(x, z)
				if not _rows.has(key) or not _shows(_boxes[key], eyes[i]):
					continue
				# One that an eye before this one sees too is in already.
				if i > 0 and _seen_by(_boxes[key], eyes, i):
					continue
				box = _boxes[key] if found.is_empty() else box.merge(_boxes[key])
				found.append_array(_rows[key])
	@warning_ignore("integer_division")
	var many := found.size() / STRIDE
	if many > multimesh.instance_count:
		@warning_ignore("integer_division")
		multimesh.instance_count = many + many / 4
	if many > 0:
		var _size := found.resize(multimesh.instance_count * STRIDE)
		multimesh.buffer = found
	multimesh.visible_instance_count = many
	custom_aabb = box.grow(_crown_m + SWAY_M)


func _moved(eyes: PackedVector3Array) -> bool:
	if eyes.size() != _from.size():
		return true
	for i in eyes.size():
		if eyes[i].distance_to(_from[i]) > _move_m:
			return true
	return false


# Whether this step shows anything of a square before the camera has gone far enough to look again.
func _shows(cell: AABB, eye: Vector3) -> bool:
	var low := cell.position - eye
	var high := cell.end - eye
	return low.max(-high).max(Vector3.ZERO).length() <= _band.y + _move_m \
			and low.abs().max(high.abs()).length() >= _band.x - FADE_M - _move_m


func _seen_by(cell: AABB, eyes: PackedVector3Array, before: int) -> bool:
	for i in before:
		if _shows(cell, eyes[i]):
			return true
	return false


static func _row(xf: Transform3D) -> PackedFloat32Array:
	var b := xf.basis
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, xf.origin.x, b.x.y, b.y.y, b.z.y, xf.origin.y, b.x.z, b.y.z, b.z.z, xf.origin.z])
