extends Node3D

# Shared MultiMesh batch pool for non-driven and tinted Threat.Painter layers.
# Collapses per-hazard / per-telegraph MeshInstance3D layers into ~8 pooled MultiMeshInstance3D draws
# and coalesces multi-tick motion updates to one upload per rendered frame via frame_pre_draw.

const BeforeDraw := preload("res://src/core/before_draw.gd")
const CueWarm := preload("res://src/combat/boss_cue_warm.gd")
const SEGMENTS := 48
const BATCH_SHADER_INC := "res://assets/shaders/telegraph_batch.gdshaderinc"

var _materials := {}
var _tri_mesh: ArrayMesh
var _quad_mesh: ArrayMesh
var _rad_mesh: ArrayMesh
var _next_entry_id := 1
var _buckets := {} # key -> SingleBucket or TriBucket
var _dirty_painters := {} # instance_id -> Painter
var _connected := false


func alloc_entry_id() -> int:
	var id := _next_entry_id
	_next_entry_id += 1
	return id


func _unit_tri_mesh() -> ArrayMesh:
	if _tri_mesh == null:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
			Vector3(0.0, 0.0, 0.0),
			Vector3(1.0, 0.0, 0.0),
			Vector3(0.0, 0.0, 1.0),
		])
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
		_tri_mesh = ArrayMesh.new()
		_tri_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _tri_mesh


func _unit_quad_mesh() -> ArrayMesh:
	if _quad_mesh == null:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
			Vector3(0.0, 0.0, -1.0),
			Vector3(0.0, 0.0, 1.0),
			Vector3(1.0, 0.0, 1.0),
			Vector3(0.0, 0.0, -1.0),
			Vector3(1.0, 0.0, 1.0),
			Vector3(1.0, 0.0, -1.0),
		])
		var cols := PackedColorArray()
		cols.resize(6)
		cols.fill(Color.WHITE)
		arrays[Mesh.ARRAY_COLOR] = cols
		_quad_mesh = ArrayMesh.new()
		_quad_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _quad_mesh


func _unit_radial_mesh() -> ArrayMesh:
	if _rad_mesh == null:
		var verts := PackedVector3Array()
		verts.resize(SEGMENTS * 6)
		var write := 0
		for i in SEGMENTS:
			var f0 := float(i) / float(SEGMENTS)
			var f1 := float(i + 1) / float(SEGMENTS)
			var a := Vector3(0.0, 0.0, f0)
			var b := Vector3(1.0, 0.0, f0)
			var p := Vector3(1.0, 0.0, f1)
			var q := Vector3(0.0, 0.0, f1)
			verts[write] = a
			verts[write + 1] = b
			verts[write + 2] = p
			verts[write + 3] = a
			verts[write + 4] = p
			verts[write + 5] = q
			write += 6
		var cols := PackedColorArray()
		cols.resize(verts.size())
		cols.fill(Color.WHITE)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = cols
		_rad_mesh = ArrayMesh.new()
		_rad_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _rad_mesh


func batch_material(shape: String, kind: String, stripes: bool, priority: int, soft: bool, cfg: Dictionary) -> ShaderMaterial:
	var key := "%s|%s|%s|%d|%s|%s" % [shape, kind, str(stripes), priority, str(soft), str(cfg["stripe_lamp"])]
	if _materials.has(key):
		return _materials[key]
	var code := "shader_type spatial;\n"
	if shape == "rad":
		code += "#define BATCH_RADIAL\n"
	if stripes:
		code += "#define STRIPES\n"
	if soft:
		code += "#define DEPTH_AWARE\n"
	code += "#include \"%s\"\n" % BATCH_SHADER_INC
	var shader := Shader.new()
	shader.code = code
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = priority
	mat.set_shader_parameter("lens", cfg["lens"])
	mat.set_shader_parameter("ink_col", cfg["ink_col"])
	mat.set_shader_parameter("is_fill", 1.0 if kind == "fill" else 0.0)
	mat.set_shader_parameter("is_fence", 1.0 if kind == "fence" else 0.0)
	if soft:
		mat.set_shader_parameter("depth_pull", cfg["depth_pull"])
	if stripes:
		mat.set_shader_parameter("stripe_pitch", cfg["stripe_pitch"])
		mat.set_shader_parameter("stripe_lamp", cfg["stripe_lamp"])
		mat.set_shader_parameter("stripe_tape", 1.0 if soft else 0.0)
		mat.set_shader_parameter("tape_dark", cfg["tape_dark"])
		mat.set_shader_parameter("tape_share", cfg["tape_share"])
		mat.set_shader_parameter("hazard_col", cfg["hazard_col"])
	_materials[key] = mat
	return mat


# A plain MeshInstance cannot warm the instanced lane and fence pipelines.
func warm_lane(host: Node, kind: String, priority: int, soft: bool, cfg: Dictionary) -> void:
	var view := MultiMeshInstance3D.new()
	view.material_override = batch_material("tri", kind, false, priority, soft, cfg)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = kind == "fence"
	mm.mesh = _unit_tri_mesh()
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	view.multimesh = mm
	CueWarm.submit(host, view)


static func pack_tris(verts: PackedVector3Array, colors: PackedColorArray, tint: Color, is_fence: bool, rel_y: PackedFloat32Array) -> PackedFloat32Array:
	var tri_count := verts.size() / 3
	var stride := 20 if is_fence else 16
	var out := PackedFloat32Array()
	if tri_count <= 0:
		return out
	out.resize(tri_count * stride)
	var tr := tint.r
	var tg := tint.g
	var tb := tint.b
	var ta := tint.a
	for t in tri_count:
		var i := t * 3
		var a := verts[i]
		var b := verts[i + 1]
		var c := verts[i + 2]
		var bx := b - a
		var bz := c - a
		var col := colors[i]
		var off := t * stride
		out[off] = bx.x
		out[off + 1] = 0.0
		out[off + 2] = bz.x
		out[off + 3] = a.x
		out[off + 4] = bx.y
		out[off + 5] = 1.0
		out[off + 6] = bz.y
		out[off + 7] = a.y
		out[off + 8] = bx.z
		out[off + 9] = 0.0
		out[off + 10] = bz.z
		out[off + 11] = a.z
		out[off + 12] = col.r * tr
		out[off + 13] = col.g * tg
		out[off + 14] = col.b * tb
		out[off + 15] = col.a * ta
		if is_fence:
			out[off + 16] = rel_y[i]
			out[off + 17] = rel_y[i + 1]
			out[off + 18] = rel_y[i + 2]
			out[off + 19] = 0.0
	return out


static func radial_transform(cx: float, cy: float, cz: float, sx: float, sz: float, r_out: float) -> Transform3D:
	return Transform3D(
		Basis(Vector3(r_out, sx * r_out, 0.0), Vector3.UP, Vector3(0.0, sz * r_out, r_out)),
		Vector3(cx, cy, cz))


static func quad_transform(c: Vector3, dir: Vector3, from_m: float, to_m: float, left_m: float, right_m: float,
		cy: float, pcx: float, pcz: float, sx: float, sz: float) -> Transform3D:
	var side := Vector3.UP.cross(dir).normalized()
	var len_m := to_m - from_m
	var half_w := (right_m - left_m) * 0.5
	var mid_lat := (left_m + right_m) * 0.5
	var p0_x := c.x + dir.x * from_m + side.x * mid_lat
	var p0_z := c.z + dir.z * from_m + side.z * mid_lat
	var p0_y := cy + sx * (p0_x - pcx) + sz * (p0_z - pcz)
	var bx := Vector3(dir.x * len_m, (sx * dir.x + sz * dir.z) * len_m, dir.z * len_m)
	var bz := Vector3(side.x * half_w, (sx * side.x + sz * side.z) * half_w, side.z * half_w)
	return Transform3D(Basis(bx, Vector3.UP, bz), Vector3(p0_x, p0_y, p0_z))


class SingleBucket:
	extends RefCounted

	var mmi: MultiMeshInstance3D
	var mm: MultiMesh
	var use_custom := false
	var stride := 16
	var capacity := 64
	var active := 0
	var dirty := false
	var buf := PackedFloat32Array()
	var ids: Array[int] = []
	var slots := {}

	func setup(parent: Node3D, label: String, mesh: Mesh, mat: Material, sort_off: float, custom: bool) -> void:
		use_custom = custom
		stride = 20 if custom else 16
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = custom
		mm.mesh = mesh
		mm.instance_count = capacity
		mm.visible_instance_count = 0
		buf.resize(capacity * stride)
		buf.fill(0.0)
		mmi = MultiMeshInstance3D.new()
		mmi.name = label
		mmi.top_level = true
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 16384.0
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mmi.sorting_offset = sort_off
		mmi.material_override = mat
		mmi.multimesh = mm
		mmi.visible = false
		parent.add_child(mmi)

	func put(entry_id: int, xf: Transform3D, col: Color, custom: Color) -> void:
		var slot: int = slots.get(entry_id, -1)
		if slot < 0:
			slot = active
			if slot >= capacity:
				var old_n := buf.size()
				capacity *= 2
				buf.resize(capacity * stride)
				for k in range(old_n, buf.size()):
					buf[k] = 0.0
				mm.instance_count = capacity
			slots[entry_id] = slot
			ids.append(entry_id)
			active += 1
		var off := slot * stride
		var b := xf.basis
		var o := xf.origin
		buf[off] = b.x.x
		buf[off + 1] = b.y.x
		buf[off + 2] = b.z.x
		buf[off + 3] = o.x
		buf[off + 4] = b.x.y
		buf[off + 5] = b.y.y
		buf[off + 6] = b.z.y
		buf[off + 7] = o.y
		buf[off + 8] = b.x.z
		buf[off + 9] = b.y.z
		buf[off + 10] = b.z.z
		buf[off + 11] = o.z
		buf[off + 12] = col.r
		buf[off + 13] = col.g
		buf[off + 14] = col.b
		buf[off + 15] = col.a
		if use_custom:
			buf[off + 16] = custom.r
			buf[off + 17] = custom.g
			buf[off + 18] = custom.b
			buf[off + 19] = custom.a
		dirty = true

	func erase(entry_id: int) -> void:
		var slot: int = slots.get(entry_id, -1)
		if slot < 0:
			return
		slots.erase(entry_id)
		var last := active - 1
		if slot != last:
			var moved_id := ids[last]
			ids[slot] = moved_id
			slots[moved_id] = slot
			var dst := slot * stride
			var src := last * stride
			for k in stride:
				buf[dst + k] = buf[src + k]
		ids.pop_back()
		active = last
		dirty = true

	func flush() -> void:
		if not dirty:
			return
		dirty = false
		if active <= 0:
			mm.visible_instance_count = 0
			mmi.visible = false
			return
		mm.buffer = buf
		mm.visible_instance_count = active
		mmi.visible = true


class TriBucket:
	extends RefCounted

	var mmi: MultiMeshInstance3D
	var mm: MultiMesh
	var use_custom := false
	var stride := 16
	var capacity := 512
	var used_end := 0
	var active := 0
	var dirty := false
	var buf := PackedFloat32Array()
	var entries := {} # entry_id -> {"start": int, "len": int, "cap": int, "data": PackedFloat32Array}

	func setup(parent: Node3D, label: String, mesh: Mesh, mat: Material, sort_off: float, custom: bool) -> void:
		use_custom = custom
		stride = 20 if custom else 16
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = custom
		mm.mesh = mesh
		mm.instance_count = capacity
		mm.visible_instance_count = 0
		buf.resize(capacity * stride)
		buf.fill(0.0)
		mmi = MultiMeshInstance3D.new()
		mmi.name = label
		mmi.top_level = true
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.extra_cull_margin = 16384.0
		mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mmi.sorting_offset = sort_off
		mmi.material_override = mat
		mmi.multimesh = mm
		mmi.visible = false
		parent.add_child(mmi)

	func put(entry_id: int, data: PackedFloat32Array, count: int) -> void:
		if count <= 0:
			erase(entry_id)
			return
		if entries.has(entry_id):
			var e: Dictionary = entries[entry_id]
			var cap: int = e["cap"]
			var old_len: int = e["len"]
			if count <= cap:
				var start: int = e["start"]
				_write_slice(start, data, count)
				if count < old_len:
					_zero_slice(start + count, old_len - count)
				e["len"] = count
				e["data"] = data
				active += count - old_len
				dirty = true
				return
			_zero_slice(int(e["start"]), old_len)
			active -= old_len
			entries.erase(entry_id)
		if used_end + count > capacity:
			_compact(active + count)
		var start_slot := used_end
		_write_slice(start_slot, data, count)
		entries[entry_id] = {"start": start_slot, "len": count, "cap": count, "data": data}
		used_end += count
		active += count
		dirty = true

	func erase(entry_id: int) -> void:
		if not entries.has(entry_id):
			return
		var e: Dictionary = entries[entry_id]
		var old_len: int = e["len"]
		_zero_slice(int(e["start"]), old_len)
		active -= old_len
		entries.erase(entry_id)
		dirty = true

	func _write_slice(start: int, data: PackedFloat32Array, count: int) -> void:
		var base := start * stride
		var n := count * stride
		for k in n:
			buf[base + k] = data[k]

	func _zero_slice(start: int, count: int) -> void:
		var base := start * stride
		var n := count * stride
		for k in n:
			buf[base + k] = 0.0

	func _compact(min_needed: int) -> void:
		var target := capacity
		while target < min_needed:
			target *= 2
		var next_buf := PackedFloat32Array()
		var cursor := 0
		for entry_id in entries:
			var e: Dictionary = entries[entry_id]
			var data: PackedFloat32Array = e["data"]
			var cnt: int = e["len"]
			e["start"] = cursor
			e["cap"] = cnt
			next_buf.append_array(data)
			cursor += cnt
		var total_floats := target * stride
		var old_size := next_buf.size()
		next_buf.resize(total_floats)
		for k in range(old_size, total_floats):
			next_buf[k] = 0.0
		buf = next_buf
		used_end = cursor
		if target != capacity:
			capacity = target
			mm.instance_count = capacity

	func flush() -> void:
		if not dirty:
			return
		dirty = false
		if active <= 0:
			used_end = 0
			mm.visible_instance_count = 0
			mmi.visible = false
			return
		if used_end > active * 2 + 512:
			_compact(active)
		mm.buffer = buf
		mm.visible_instance_count = used_end
		mmi.visible = true


func _enter_tree() -> void:
	if not _connected:
		BeforeDraw.moment().connect(_flush)
		_connected = true


func _exit_tree() -> void:
	if _connected and BeforeDraw.moment().is_connected(_flush):
		BeforeDraw.moment().disconnect(_flush)
	_connected = false
	_buckets.clear()
	_dirty_painters.clear()
	_materials.clear()
	_tri_mesh = null
	_quad_mesh = null
	_rad_mesh = null


func mark_dirty(painter) -> void:
	_dirty_painters[painter.get_instance_id()] = painter


func unmark_dirty(painter) -> void:
	_dirty_painters.erase(painter.get_instance_id())


func _bucket(key: String, shape: String, kind: String, stripes: bool, priority: int, soft: bool, sort_off: float, cfg: Dictionary):
	if _buckets.has(key):
		return _buckets[key]
	var mat := batch_material(shape, kind, stripes, priority, soft, cfg)
	if shape == "tri":
		var b := TriBucket.new()
		b.setup(self, "Batch_%s" % key.replace("|", "_"), _unit_tri_mesh(), mat, sort_off, kind == "fence")
		_buckets[key] = b
		return b
	var sb := SingleBucket.new()
	var mesh := _unit_radial_mesh() if shape == "rad" else _unit_quad_mesh()
	sb.setup(self, "Batch_%s" % key.replace("|", "_"), mesh, mat, sort_off, shape == "rad")
	_buckets[key] = sb
	return sb


func submit_tris(key: String, entry_id: int, data: PackedFloat32Array, tri_count: int,
		kind: String, stripes: bool, priority: int, soft: bool, sort_off: float, cfg: Dictionary) -> void:
	var b: TriBucket = _bucket(key, "tri", kind, stripes, priority, soft, sort_off, cfg)
	b.put(entry_id, data, tri_count)


func submit_radial(key: String, entry_id: int, xf: Transform3D, col: Color, custom: Color,
		kind: String, stripes: bool, priority: int, soft: bool, sort_off: float, cfg: Dictionary) -> void:
	var b: SingleBucket = _bucket(key, "rad", kind, stripes, priority, soft, sort_off, cfg)
	b.put(entry_id, xf, col, custom)


func submit_quad(key: String, entry_id: int, xf: Transform3D, col: Color,
		kind: String, stripes: bool, priority: int, soft: bool, sort_off: float, cfg: Dictionary) -> void:
	var b: SingleBucket = _bucket(key, "quad", kind, stripes, priority, soft, sort_off, cfg)
	b.put(entry_id, xf, col, Color.BLACK)


func remove(key: String, entry_id: int) -> void:
	if _buckets.has(key):
		_buckets[key].erase(entry_id)


func _flush() -> void:
	if not _dirty_painters.is_empty():
		var batch := _dirty_painters.values()
		_dirty_painters.clear()
		for painter in batch:
			if is_instance_valid(painter):
				painter.flush_deferred()
	for b in _buckets.values():
		b.flush()
