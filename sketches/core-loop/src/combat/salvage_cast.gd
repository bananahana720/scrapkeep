extends RefCounted

const HordeSkin := preload("res://src/combat/horde_skin.gd")
const Palette := preload("res://src/core/palette.gd")

enum { IRON, RUBBER, OXIDE, OCHRE, BRASS, BONE, STEEL, GLASS, RIM, TEAL, LENS }
const FINISHES := [
	{ "dye": Color("3a4a6e"), "rough": 0.62, "metal": 0.42, "rim": 0.28 },
	{ "dye": Color("100e1c"), "rough": 0.94, "metal": 0.0 },
	{ "dye": Color("fb4d23"), "rough": 0.52, "metal": 0.06, "rim": 0.24 },
	{ "dye": Color("ffa320"), "rough": 0.46, "metal": 0.10, "rim": 0.28 },
	{ "dye": Color("ffc457"), "rough": 0.14, "metal": 0.90, "rim": 1.0, "gain": 3.2 },
	{ "dye": Color("fff2c8"), "rough": 0.20, "metal": 0.0, "rim": 0.44, "gain": 1.7 },
	{ "dye": Color("bce6ff"), "rough": 0.22, "metal": 0.84, "rim": 1.0, "gain": 2.4 },
	{ "dye": Color("ff5614"), "rough": 0.14, "metal": 0.0, "gain": 5.0 },
	{ "dye": Color("ecd7a3"), "rough": 0.30, "metal": 0.48 },
	{ "dye": Color("19dfd7"), "rough": 0.48, "metal": 0.08, "rim": 0.28 },
	{ "dye": Color("59ffff"), "rough": 0.14, "metal": 0.0, "gain": 4.5 },
]

# What gives light or is glass never wears: a worn eye or a worn warning would be read late.
const UNWORN := [BONE, GLASS, RIM, LENS]
# A spot of the worn paint (Palette.COAT_TINT) without a stain or a chip.
const COAT_CLEAN := Vector2(13.5, 223.5) / 512.0

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()
var _side := 1.0
var _buried_at := INF


# The shadow under the wheels of a rolling machine. It comes with the first of them that touches ground.
static func warm_treads() -> Node3D:
	var view := TreadBatch.new(Contacts.patch())
	view.remove_from_group(TreadBatch.GROUP)
	view.multimesh.instance_count = 1
	return view


# Dense groups of four. Moving the last group into a hole keeps hidden treads
# out of the draw and resets interpolation only for the reassigned slots.
class TreadBatch extends MultiMeshInstance3D:
	const GROUP := &"enemy_tread_batches"
	var handles: Array[Contacts] = []

	func _init(box: BoxMesh) -> void:
		name = "EnemyTreads"
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = box
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		set_instance_shader_parameter(&"opacity", 0.98)
		add_to_group(GROUP)

	func acquire(handle: Contacts) -> void:
		handles.append(handle)
		var count := handles.size() * 4
		if count > multimesh.instance_count:
			multimesh.instance_count = maxi(count, multimesh.instance_count * 2)
			for item in handles:
				write(item, true)
		else:
			write(handle, true)
		multimesh.visible_instance_count = count

	func write(handle: Contacts, snap := false) -> void:
		var start := handles.find(handle) * 4
		var world := handle.global_transform
		for i in 4:
			multimesh.set_instance_transform(start + i, world * handle.patch_pose(i))
			if snap:
				multimesh.reset_instance_physics_interpolation(start + i)

	func release(handle: Contacts) -> void:
		var index := handles.find(handle)
		var last: Contacts = handles.pop_back()
		if index < handles.size():
			handles[index] = last
			write(last, true)
		multimesh.visible_instance_count = handles.size() * 4
		if handles.is_empty():
			hide()
			queue_free()


class Contacts extends Node3D:
	const SHADOW := preload("res://assets/shaders/roll_shadow.gdshader")
	var _box: BoxMesh
	var _batch: TreadBatch
	var multimesh: MultiMesh:
		get:
			return _batch.multimesh if is_instance_valid(_batch) else null
	var _floor: float
	var _radius: float
	var _span: float
	var _patches: Array[Transform3D] = []
	# How much of its machine the lens leaves. A patch alone is a black hole that belongs to nothing, so it shrinks away
	# with it.
	var _left := 1.0

	static func patch() -> BoxMesh:
		var box := BoxMesh.new()
		box.size = Vector3(2.0, 0.6, 2.0)
		var shade := ShaderMaterial.new()
		shade.shader = SHADOW
		shade.render_priority = -8
		box.material = shade
		return box

	func _init(parent: Node3D, box: BoxMesh, floor_y: float, radius: float, span: float) -> void:
		name = "TreadContacts"
		_floor = floor_y
		_radius = radius
		_span = span
		_box = box
		_patches.resize(4)
		visible = false
		set_notify_transform(true)
		visibility_changed.connect(_sync)
		parent.add_child(self)
		if parent.has_signal(&"lens_left"):
			var _heard := Signal(parent, &"lens_left").connect(func(share: float) -> void:
				_left = share
				_sync())

	func _enter_tree() -> void:
		_sync()

	func _exit_tree() -> void:
		_detach()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED and is_instance_valid(_batch):
			_batch.write(self)

	func _detach() -> void:
		if is_instance_valid(_batch):
			_batch.release(self)
		_batch = null

	func _sync() -> void:
		if _left <= 0.0 or not is_inside_tree() or not is_visible_in_tree():
			_detach()
			return
		if is_instance_valid(_batch):
			_batch.write(self)
			return
		var viewport := get_viewport()
		for batch in get_tree().get_nodes_in_group(TreadBatch.GROUP):
			if batch.get_viewport() == viewport and not batch.is_queued_for_deletion():
				_batch = batch
				break
		if _batch == null:
			_batch = TreadBatch.new(_box)
			viewport.add_child(_batch)
		_batch.acquire(self)

	static func reset_for_tests() -> void:
		var tree := Engine.get_main_loop() as SceneTree
		for batch in tree.get_nodes_in_group(TreadBatch.GROUP):
			for handle in batch.handles.duplicate():
				handle.hide()
			batch.free()

	func patch_pose(index: int) -> Transform3D:
		return _patches[index].scaled_local(Vector3(_left, 1.0, _left))

	func _place(index: int, pose: Transform3D) -> void:
		if _patches[index].is_equal_approx(pose):
			return
		_patches[index] = pose

	func project(frame: Transform3D, normal: Vector3, left: Vector3, right: Vector3) -> void:
		var up := (global_basis.inverse() * normal).normalized()
		var layer := Basis(Quaternion(Vector3.UP, up))
		var tread := frame.basis.z.slide(up).normalized() * _span
		for index in 2:
			var point := frame * (left if index == 0 else right)
			var gap := up.dot(point - Vector3.UP * _floor)
			var lift := smoothstep(0.035, 0.42, gap)
			var center := point + up * (0.245 * lift - gap)
			var reach := _radius * (1.0 + 0.26 * lift)
			var plane := layer.scaled_local(Vector3(reach, 1.0, reach))
			_place(index * 2, Transform3D(plane, center - tread))
			_place(index * 2 + 1, Transform3D(plane, center + tread))
		if visible:
			_sync()
		else:
			show()


static func finishes(base: Color) -> Dictionary:
	var colors := Image.create_empty(64, FINISHES.size(), false, Image.FORMAT_RGBAH)
	var metals := Image.create_empty(1, FINISHES.size(), false, Image.FORMAT_RGBA8)
	for index in FINISHES.size():
		var row: Dictionary = FINISHES[index]
		var dye: Color = row.dye.srgb_to_linear() / base.srgb_to_linear() * row.get("gain", 1.0)
		metals.set_pixel(0, index, Color(row.get("rim", 0.0), row.rough, row.metal))
		for column in colors.get_width():
			var exposure := minf(column / 31.0, 1.0)
			var shade := lerpf(0.08, 1.94, exposure)
			if row.has("rim"):
				shade += smoothstep(0.68, 1.0, exposure) * row.rim * 3.0
			var sample := dye * (1.0 if index in [GLASS, RIM, LENS] else shade)
			sample.a = 1.0
			colors.set_pixel(column, index, sample)
	return {"color": ImageTexture.create_from_image(colors), "metal": ImageTexture.create_from_image(metals), "palette": colors}


static func finish(material: StandardMaterial3D, maps: Dictionary) -> void:
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.albedo_texture = maps.color
	HordeSkin.set_atlas(material, maps.palette)
	material.metallic = 1.0
	material.metallic_specular = 0.78
	material.rim_enabled = true
	material.rim = 0.86
	material.rim_tint = 0.8
	material.rim_texture = maps.metal
	material.roughness = 1.0
	material.metallic_texture = maps.metal
	material.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	material.roughness_texture = maps.metal
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN


# The same worn paint as on the other machines, over the finishes of the cast. For a mesh that was made with worn().
static func wear_coat(material: StandardMaterial3D) -> void:
	material.normal_enabled = true
	material.detail_enabled = true
	material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	material.detail_albedo = Palette.COAT_TINT
	material.detail_normal = Palette.COAT_RELIEF
	# The finishes lie in rows a texel high, so nothing may be blended; only the coat has smaller sizes of itself.
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	# The second layout carries the coat, not a baked shade.
	material.set_meta("bake_smooth", true)


# Where the worn paint lies on each face, and which way is right there. It is laid on the cast as it was built, so it
# moves with a leg or a jaw instead of swimming over it.
func worn(mesh: ArrayMesh) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(0)
	var places := PackedVector2Array()
	var _places_made := places.resize(_points.size())
	var rights := PackedFloat32Array()
	var _rights_made := rights.resize(_points.size() * 4)
	for corner in range(0, _indices.size(), 3):
		var a := _points[_indices[corner]]
		var normal := (_points[_indices[corner + 2]] - a).cross(_points[_indices[corner + 1]] - a)
		var axis := normal.abs().max_axis_index()
		var right := Vector3.BACK if axis == Vector3.AXIS_X else Vector3.RIGHT
		var down := Vector3.BACK if axis == Vector3.AXIS_Y else Vector3.DOWN
		var turn := signf(normal.cross(right).dot(-down))
		for index in range(corner, corner + 3):
			var at := _indices[index]
			var point := _points[at]
			var row := int(_uvs[at].y * FINISHES.size())
			places[at] = COAT_CLEAN if row in UNWORN else Vector2(point.dot(right), point.dot(down)) / Palette.COAT_METRES
			rights[at * 4] = right.x
			rights[at * 4 + 1] = right.y
			rights[at * 4 + 2] = right.z
			rights[at * 4 + 3] = turn
	arrays[Mesh.ARRAY_TEX_UV2] = places
	arrays[Mesh.ARRAY_TANGENT] = rights
	var out := ArrayMesh.new()
	out.blend_shape_mode = mesh.blend_shape_mode
	for shape in mesh.get_blend_shape_count():
		out.add_blend_shape(mesh.get_blend_shape_name(shape))
	var poses := mesh.surface_get_blend_shape_arrays(0)
	for pose in poses:
		pose[Mesh.ARRAY_TANGENT] = rights
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, poses)
	return out


func _expression(points: PackedVector3Array, normals: PackedVector3Array) -> Array:
	var pose := []
	pose.resize(Mesh.ARRAY_MAX)
	pose[Mesh.ARRAY_VERTEX] = points
	pose[Mesh.ARRAY_NORMAL] = normals
	return pose


func _mesh(joints := PackedInt32Array(), weights := PackedFloat32Array(), shapes := {}, uv2 := PackedVector2Array()) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	if not uv2.is_empty():
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
	if not joints.is_empty():
		arrays[Mesh.ARRAY_BONES] = joints
		arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	var poses: Array[Array] = []
	if not shapes.is_empty():
		mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
		for label in shapes:
			mesh.add_blend_shape(label)
			poses.append(shapes[label])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, poses)
	return mesh


func _ring(center: float, height: float, width: float, radius: float, sides := 8) -> Array[Vector2]:
	var outline: Array[Vector2] = []
	for index in sides:
		var angle := (0.5 - index) * TAU / sides
		outline.append(Vector2(center + width * cos(angle), height + radius * sin(angle)))
	return outline


func _cast(outline: Array[Vector2], back: float, front: float, paint: int, bevel := 0.0, edge: int = STEEL) -> void:
	var base := PackedVector3Array()
	var lip := PackedVector3Array()
	var center := Vector2.ZERO
	for point in outline:
		base.append(Vector3(point.x, point.y, back))
		lip.append(Vector3(point.x, point.y, front - bevel * 0.42))
		center += point
	_bridge(base, lip, paint)
	if back < _buried_at:
		base.reverse()
		_face(base, paint)
	if bevel > 0.0:
		center /= outline.size()
		var inset := PackedVector3Array()
		for point in outline:
			var inner := point.lerp(center, bevel)
			inset.append(Vector3(inner.x, inner.y, front))
		_bridge(lip, inset, edge)
		lip = inset
	_face(lip, paint)


func _bridge(base: PackedVector3Array, top: PackedVector3Array, paint: int) -> void:
	for index in base.size():
		var next := (index + 1) % base.size()
		_face([base[index], base[next], top[next], top[index]], paint)


func _face(points: PackedVector3Array, paint: int) -> void:
	var start := _points.size()
	var normal := (points[2] - points[0]).cross(points[1] - points[0]).normalized()
	var center := Vector3.ZERO
	for point in points:
		center += point
	center /= points.size()
	for point in points:
		var radial := (point - center).normalized()
		var crown := (normal + radial * (0.61 if absf(normal.z) > 0.95 else 0.28)).normalized()
		var light := 0.24 + 0.14 * normal.y + 0.19 * radial.y + 0.07 * radial.z
		if point.z < 0.6 and paint in [IRON, STEEL]:
			light -= 0.1
		crown.x *= _side
		point.x *= _side
		_points.append(point)
		_normals.append(crown)
		_colors.append(Color.BLACK if paint == RIM else Color.WHITE)
		_uvs.append(Vector2(0.75 if paint == RIM else clampf(light, 0.01, 0.48), (paint + 0.5) / FINISHES.size()))
	for offset in range(1, points.size() - 1):
		_indices.append(start)
		_indices.append(start + offset + int(_side < 0.0))
		_indices.append(start + offset + int(_side > 0.0))
