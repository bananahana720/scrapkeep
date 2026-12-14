extends RefCounted

enum { IRON, RUBBER, OXIDE, OCHRE, BRASS, BONE, STEEL, GLASS, RIM, TEAL, LENS }
const CATCHLIGHT_U := 31.5 / 64.0
const FINISHES := [
	{ "dye": Color("445781"), "rough": 0.28, "metal": 0.58, "rim": 0.52 },
	{ "dye": Color("100e1c"), "rough": 0.91, "metal": 0.0 },
	{ "dye": Color("fb4d23"), "rough": 0.51, "metal": 0.06, "rim": 0.19 },
	{ "dye": Color("ffa320"), "rough": 0.46, "metal": 0.1, "rim": 0.24 },
	{ "dye": Color("ffc457"), "rough": 0.14, "metal": 0.82, "rim": 0.98, "gain": 2.9 },
	{ "dye": Color("fff2c8"), "rough": 0.61, "metal": 0.0, "gain": 1.7 },
	{ "dye": Color("bce6ff"), "rough": 0.16, "metal": 0.77, "rim": 1.0, "gain": 2.4 },
	{ "dye": Color("ff7314"), "rough": 0.08, "metal": 0.0, "gain": 5.0 },
	{ "dye": Color("ecd7a3"), "rough": 0.29, "metal": 0.36 },
	{ "dye": Color("19dfd7"), "rough": 0.48, "metal": 0.08, "rim": 0.23 },
	{ "dye": Color("59ffff"), "rough": 0.08, "metal": 0.0, "gain": 4.5 },
]

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()
var _side := 1.0
var _buried_at := INF


class Contacts extends MultiMeshInstance3D:
	const SHADOW := preload("res://assets/shaders/roll_shadow.gdshader")
	var _floor: float
	var _radius: float
	var _span: float
	var _patches: Array[Transform3D] = []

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
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = box
		batch.instance_count = 4
		_patches.resize(batch.instance_count)
		multimesh = batch
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visible = false
		parent.add_child(self)
		set_instance_shader_parameter(&"opacity", 0.86)

	func patch_pose(index: int) -> Transform3D:
		return _patches[index]

	func _place(index: int, pose: Transform3D) -> void:
		if _patches[index].is_equal_approx(pose):
			return
		_patches[index] = pose
		multimesh.set_instance_transform(index, pose)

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
		visible = true


static func finishes(base: Color) -> Dictionary:
	var colors := Image.create_empty(64, FINISHES.size(), false, Image.FORMAT_RGBAH)
	var metals := Image.create_empty(1, FINISHES.size(), false, Image.FORMAT_RGBA8)
	var glint := Color("ecfbff").srgb_to_linear() / base.srgb_to_linear() * 6.0
	for index in FINISHES.size():
		var row: Dictionary = FINISHES[index]
		var dye: Color = row.dye.srgb_to_linear() / base.srgb_to_linear() * row.get("gain", 1.0)
		metals.set_pixel(0, index, Color(row.get("rim", 0.0), row.rough, row.metal))
		for column in colors.get_width():
			var exposure := minf(column / 31.0, 1.0)
			var shade := lerpf(0.13, 1.87, exposure)
			if row.has("rim"):
				shade += smoothstep(0.72, 1.0, exposure) * row.rim * 2.6
			var sample := dye * (1.0 if index == RIM else shade)
			if index in [GLASS, LENS]:
				var caustic := 1.38 - 1.24 * smoothstep(0.18, 0.71, exposure)
				sample = (dye * caustic).lerp(glint, 0.42 * smoothstep(0.72, 0.94, exposure)) if column < 31 else glint
			sample.a = 1.0
			colors.set_pixel(column, index, sample)
	return {"color": ImageTexture.create_from_image(colors), "metal": ImageTexture.create_from_image(metals)}


static func finish(material: StandardMaterial3D, maps: Dictionary) -> void:
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.albedo_texture = maps.color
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


func _catchlight(center: Vector3, radius: float, glass: int) -> void:
	var spot := PackedVector3Array()
	for point in _ring(center.x, center.y, radius, radius * 0.88):
		spot.append(Vector3(point.x, point.y, center.z))
	_face(spot, glass)
	for index in range(_uvs.size() - spot.size(), _uvs.size()):
		_uvs[index].x = CATCHLIGHT_U


func _cast(outline: Array[Vector2], back: float, front: float, paint: int, bevel := 0.0, edge := STEEL) -> void:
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
