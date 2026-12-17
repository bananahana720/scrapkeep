extends MultiMeshInstance3D

var _bodies: Array[Node3D] = []
var _slots: Dictionary[Node3D, int] = {}
var _buf := PackedFloat32Array()
var _stride := 12
var _capacity := 0
var _dirty := false
var _reset_slots := PackedInt32Array()


static func _stride_for(mesh: MultiMesh) -> int:
	var s := 8 if mesh.transform_format == MultiMesh.TRANSFORM_2D else 12
	if mesh.use_colors:
		s += 4
	if mesh.use_custom_data:
		s += 4
	return s


static func _init_identity_buf(capacity: int, stride: int, use_colors: bool) -> PackedFloat32Array:
	var buf := PackedFloat32Array()
	buf.resize(capacity * stride)
	for slot in capacity:
		var o := slot * stride
		buf[o] = 1.0
		buf[o + 5] = 1.0
		buf[o + 10] = 1.0
		if use_colors:
			buf[o + 12] = 1.0
			buf[o + 13] = 1.0
			buf[o + 14] = 1.0
			buf[o + 15] = 1.0
	return buf


static func reserve(mesh: MultiMesh, capacity: int) -> void:
	mesh.instance_count = capacity
	mesh.visible_instance_count = 0
	if capacity <= 0:
		return
	var stride := _stride_for(mesh)
	# Interpolated bounds include spare slots, even when the visible count is zero.
	var buf := _init_identity_buf(capacity, stride, mesh.use_colors)
	mesh.buffer = buf


func _ensure_buf() -> void:
	if multimesh == null:
		return
	var cap := multimesh.instance_count
	var s := _stride_for(multimesh)
	if cap == _capacity and s == _stride and _buf.size() == cap * s:
		return
	_capacity = cap
	_stride = s
	_buf = _init_identity_buf(cap, s, multimesh.use_colors)
	for i in mini(_bodies.size(), cap):
		_write_xf(i, transform_for(_bodies[i]))
		if multimesh.use_colors:
			_write_col(i, color_for(_bodies[i]))


func _write_xf(slot: int, xf: Transform3D) -> void:
	var o := slot * _stride
	var b := xf.basis
	var p := xf.origin
	_buf[o] = b.x.x
	_buf[o + 1] = b.y.x
	_buf[o + 2] = b.z.x
	_buf[o + 3] = p.x
	_buf[o + 4] = b.x.y
	_buf[o + 5] = b.y.y
	_buf[o + 6] = b.z.y
	_buf[o + 7] = p.y
	_buf[o + 8] = b.x.z
	_buf[o + 9] = b.y.z
	_buf[o + 10] = b.z.z
	_buf[o + 11] = p.z


func _write_col(slot: int, col: Color) -> void:
	var o := slot * _stride + 12
	_buf[o] = col.r
	_buf[o + 1] = col.g
	_buf[o + 2] = col.b
	_buf[o + 3] = col.a


func _copy_slot_buf(dst: int, src: int) -> void:
	var doff := dst * _stride
	var soff := src * _stride
	for k in _stride:
		_buf[doff + k] = _buf[soff + k]


func _reset_slot_identity(slot: int) -> void:
	var o := slot * _stride
	_buf[o] = 1.0
	_buf[o + 1] = 0.0
	_buf[o + 2] = 0.0
	_buf[o + 3] = 0.0
	_buf[o + 4] = 0.0
	_buf[o + 5] = 1.0
	_buf[o + 6] = 0.0
	_buf[o + 7] = 0.0
	_buf[o + 8] = 0.0
	_buf[o + 9] = 0.0
	_buf[o + 10] = 1.0
	_buf[o + 11] = 0.0
	if _stride >= 16:
		_buf[o + 12] = 1.0
		_buf[o + 13] = 1.0
		_buf[o + 14] = 1.0
		_buf[o + 15] = 1.0


func transform_for(body: Node3D) -> Transform3D:
	return body.global_transform


func color_for(_body: Node3D) -> Color:
	return Color.WHITE


func refresh_color(slot: int) -> void:
	_ensure_buf()
	if multimesh.use_colors and slot >= 0 and slot < _bodies.size():
		var col := color_for(_bodies[slot])
		_write_col(slot, col)
		multimesh.set_instance_color(slot, col)


func refresh() -> void:
	_ensure_buf()
	var n := _bodies.size()
	if n == 0:
		return
	for slot in n:
		_write_xf(slot, transform_for(_bodies[slot]))
	multimesh.buffer = _buf
	_dirty = false


func write_slot_pos_only(slot: int, ox: float, oy: float, oz: float) -> void:
	_ensure_buf()
	var o := slot * _stride
	_buf[o + 3] = ox
	_buf[o + 7] = oy
	_buf[o + 11] = oz
	_dirty = true


func write_slot_yaw_pos(slot: int, cos_y: float, sin_y: float, ox: float, oy: float, oz: float) -> void:
	_ensure_buf()
	var o := slot * _stride
	_buf[o] = cos_y
	_buf[o + 1] = 0.0
	_buf[o + 2] = sin_y
	_buf[o + 3] = ox
	_buf[o + 4] = 0.0
	_buf[o + 5] = 1.0
	_buf[o + 6] = 0.0
	_buf[o + 7] = oy
	_buf[o + 8] = -sin_y
	_buf[o + 9] = 0.0
	_buf[o + 10] = cos_y
	_buf[o + 11] = oz
	_dirty = true


func write_slot_transform_deferred(slot: int, xf: Transform3D) -> void:
	_ensure_buf()
	_write_xf(slot, xf)
	_dirty = true


func write_slot_color_deferred(slot: int, r: float, g: float, b: float, a: float) -> void:
	_ensure_buf()
	if _stride >= 16:
		var o := slot * _stride + 12
		_buf[o] = r
		_buf[o + 1] = g
		_buf[o + 2] = b
		_buf[o + 3] = a
		_dirty = true


func buffer_stride() -> int:
	_ensure_buf()
	return _stride


func raw_buffer() -> PackedFloat32Array:
	_ensure_buf()
	return _buf


func take_raw_buffer() -> PackedFloat32Array:
	_ensure_buf()
	var out := _buf
	_buf = PackedFloat32Array()
	return out


func return_raw_buffer(buf: PackedFloat32Array, is_dirty: bool) -> void:
	_buf = buf
	if is_dirty:
		_dirty = true
		flush()


func commit_raw_buffer(buf: PackedFloat32Array) -> void:
	_buf = buf
	_dirty = true
	flush()


func flush() -> void:
	if not _dirty or multimesh == null or _capacity <= 0:
		return
	_dirty = false
	multimesh.buffer = _buf
	if not _reset_slots.is_empty():
		for s in _reset_slots:
			if s >= 0 and s < _capacity:
				multimesh.reset_instance_physics_interpolation(s)
		_reset_slots.clear()


func attach(body: Node3D) -> void:
	_ensure_buf()
	if _slots.has(body):
		follow(body)
		return
	var slot := _bodies.size()
	if slot == multimesh.instance_count:
		var new_cap := maxi(1, slot * 2)
		var old_buf := _buf
		var old_len := slot * _stride
		multimesh.instance_count = new_cap
		_capacity = new_cap
		_buf = _init_identity_buf(new_cap, _stride, multimesh.use_colors)
		for k in old_len:
			_buf[k] = old_buf[k]
		_slots[body] = slot
		if "proxy_slot" in body:
			body.proxy_slot = slot
		_bodies.append(body)
		_write_xf(slot, transform_for(body))
		if multimesh.use_colors:
			_write_col(slot, color_for(body))
		multimesh.buffer = _buf
		multimesh.visible_instance_count = slot + 1
		multimesh.reset_instances_physics_interpolation()
		_dirty = false
		_reset_slots.clear()
		if slot == 0:
			show()
		return
	_slots[body] = slot
	if "proxy_slot" in body:
		body.proxy_slot = slot
	_bodies.append(body)
	var xf := transform_for(body)
	_write_xf(slot, xf)
	if multimesh.use_colors:
		var col := color_for(body)
		_write_col(slot, col)
		multimesh.set_instance_color(slot, col)
	multimesh.set_instance_transform(slot, xf)
	multimesh.visible_instance_count = slot + 1
	multimesh.reset_instance_physics_interpolation(slot)
	if slot == 0:
		show()


func follow(body: Node3D) -> void:
	var slot: int = _slots.get(body, -1)
	if slot < 0:
		return
	_ensure_buf()
	var xf := transform_for(body)
	_write_xf(slot, xf)
	multimesh.set_instance_transform(slot, xf)


func follow_slot(slot: int, xf: Transform3D) -> void:
	_ensure_buf()
	_write_xf(slot, xf)
	multimesh.set_instance_transform(slot, xf)


func _place(slot: int, body: Node3D, xf: Transform3D) -> void:
	_bodies[slot] = body
	_slots[body] = slot
	if "proxy_slot" in body:
		body.proxy_slot = slot
	_write_xf(slot, xf)
	multimesh.set_instance_transform(slot, xf)
	refresh_color(slot)
	multimesh.reset_instance_physics_interpolation(slot)


# One MultiMesh draw submits its entire visible prefix, even if only one hull
# is on screen. Keep hidden slots live so a camera turn needs no new bodies.
func fit_view(planes: Array[Plane]) -> void:
	_ensure_buf()
	if _dirty:
		flush()
	var shown := multimesh.visible_instance_count
	var end := _bodies.size()
	if not planes.is_empty() and end > 0:
		var hull := multimesh.mesh.get_aabb()
		var hc := hull.get_center()
		var h_half := hull.size.length() * 0.5
		var slot := 0
		while slot < end:
			if not _in_view_slot(planes, slot, hc, h_half, slot < shown):
				end -= 1
				while slot < end and not _in_view_slot(planes, end, hc, h_half, end < shown):
					end -= 1
				if slot == end:
					break
				var outgoing := _bodies[slot]
				var pose_out := pose(slot)
				var pose_in := pose(end)
				_place(slot, _bodies[end], pose_in)
				_place(end, outgoing, pose_out)
			slot += 1
	if end != shown:
		multimesh.visible_instance_count = end


func _in_view_slot(planes: Array[Plane], slot: int, hc: Vector3, h_half: float, shown: bool) -> bool:
	var o := slot * _stride
	var cx := _buf[o] * hc.x + _buf[o + 1] * hc.y + _buf[o + 2] * hc.z + _buf[o + 3]
	var cy := _buf[o + 4] * hc.x + _buf[o + 5] * hc.y + _buf[o + 6] * hc.z + _buf[o + 7]
	var cz := _buf[o + 8] * hc.x + _buf[o + 9] * hc.y + _buf[o + 10] * hc.z + _buf[o + 11]
	var centre := Vector3(cx, cy, cz)
	# Allow motion between physics poses. Release a departing hull later than
	# an incoming one so the two never trade slots on every edge crossing.
	var reach := h_half + (2.5 if shown else 1.5)
	for plane in planes:
		if plane.distance_to(centre) > reach:
			return false
	return true


func detach(body: Node3D) -> void:
	var slot: int = _slots.get(body, -1)
	if slot < 0:
		return
	_ensure_buf()
	_slots.erase(body)
	if "proxy_slot" in body:
		body.proxy_slot = -1
	var last := _bodies.size() - 1
	if slot != last:
		_place(slot, _bodies[last], pose(last))
	_bodies.pop_back()
	_reset_slot_identity(last)
	multimesh.set_instance_transform(last, Transform3D.IDENTITY)
	multimesh.visible_instance_count = last
	if last == 0:
		hide()


func pose(index: int) -> Transform3D:
	_ensure_buf()
	var o := index * _stride
	return Transform3D(
		Basis(
			Vector3(_buf[o], _buf[o + 4], _buf[o + 8]),
			Vector3(_buf[o + 1], _buf[o + 5], _buf[o + 9]),
			Vector3(_buf[o + 2], _buf[o + 6], _buf[o + 10])
		),
		Vector3(_buf[o + 3], _buf[o + 7], _buf[o + 11])
	)
