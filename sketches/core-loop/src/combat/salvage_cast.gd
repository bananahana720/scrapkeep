extends RefCounted

enum { IRON, RUBBER, OXIDE, OCHRE, BRASS, BONE, STEEL, GLASS, RIM, TEAL, LENS }
const FINISHES := [
	{ "dye": Color("445781"), "rough": 0.28, "metal": 0.58, "rim": 0.52 },
	{ "dye": Color("100e1c"), "rough": 0.91, "metal": 0.0 },
	{ "dye": Color("fb4d23"), "rough": 0.24, "metal": 0.11, "rim": 0.34 },
	{ "dye": Color("ffa320"), "rough": 0.27, "metal": 0.16, "rim": 0.38 },
	{ "dye": Color("ffc457"), "rough": 0.18, "metal": 0.78, "rim": 0.94, "gain": 3.2 },
	{ "dye": Color("fff2c8"), "rough": 0.61, "metal": 0.0, "gain": 1.7 },
	{ "dye": Color("bce6ff"), "rough": 0.2, "metal": 0.71, "rim": 1.0, "gain": 2.4 },
	{ "dye": Color("ff5614"), "rough": 0.2, "metal": 0.0, "gain": 5.0 },
	{ "dye": Color("ecd7a3"), "rough": 0.29, "metal": 0.36 },
	{ "dye": Color("19dfd7"), "rough": 0.24, "metal": 0.13, "rim": 0.46 },
	{ "dye": Color("59ffff"), "rough": 0.19, "metal": 0.0, "gain": 4.5 },
]

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _indices := PackedInt32Array()
var _side := 1.0
var _buried_at := INF


static func finishes(base: Color) -> Dictionary:
	var colors := Image.create_empty(64, FINISHES.size(), false, Image.FORMAT_RGBAH)
	var metals := Image.create_empty(1, FINISHES.size(), false, Image.FORMAT_RGBA8)
	for index in FINISHES.size():
		var row: Dictionary = FINISHES[index]
		var dye: Color = row.dye.srgb_to_linear() / base.srgb_to_linear() * row.get("gain", 1.0)
		metals.set_pixel(0, index, Color(row.get("rim", 0.0), row.rough, row.metal))
		for column in colors.get_width():
			var exposure := minf(column / 31.0, 1.0)
			var shade := lerpf(0.13, 1.87, exposure)
			if row.has("rim"):
				shade += smoothstep(0.72, 1.0, exposure) * row.rim * 2.6
			var sample := dye * (1.0 if index in [GLASS, RIM, LENS] else shade)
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


func _mesh(joints := PackedInt32Array(), weights := PackedFloat32Array(), shapes := {}) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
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
