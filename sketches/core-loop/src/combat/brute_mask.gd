extends RefCounted

enum { IRON, RUBBER, OXIDE, OCHRE, BRASS, BONE, STEEL, GLASS, RIM }
const FINISHES := [Color("4f5671"), Color("161520"), Color("b94729"), Color("ff8b32"),
	Color("ffcd5d"), Color("fff0c5"), Color("c3cddd"), Color("ff5614"), Color("ecd7a3")]
const HOOD_WEIGHT := 0.68
enum { FEET, REAR, LEFT_PAD, RIGHT_PAD }

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uvs := PackedVector2Array()
var _joints := PackedInt32Array()
var _weights := PackedFloat32Array()
var _indices := PackedInt32Array()
var _side := 1.0
var _joint := FEET
var _weight := 1.0
var _piston := false


static func enamel(base: Color) -> ImageTexture:
	var strip := Image.create_empty(1, FINISHES.size(), false, Image.FORMAT_RGBAH)
	for index in FINISHES.size():
		var dye: Color = FINISHES[index].srgb_to_linear() / base.srgb_to_linear()
		if index == GLASS:
			dye *= 5.0
		elif index in [BONE, BRASS]:
			dye *= 1.8
		dye.a = 1.0
		strip.set_pixel(0, index, dye)
	return ImageTexture.create_from_image(strip)


func build() -> ArrayMesh:
	_jaw()
	_hood()
	for side in [-1.0, 1.0]:
		_side = side
		_bind(REAR, HOOD_WEIGHT)
		_brow()
		_bind(FEET)
		_tusk()
		_cast([Vector2(0.35, -0.51), Vector2(0.76, -0.51), Vector2(0.91, -1.08),
			Vector2(0.29, -1.08)], -0.42, 1.02, IRON, 0.19, STEEL)
		_bind(LEFT_PAD if side < 0.0 else RIGHT_PAD)
		_gauntlet()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_BONES] = _joints
	arrays[Mesh.ARRAY_WEIGHTS] = _weights
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _jaw() -> void:
	_cast([Vector2(-0.83, 0.2), Vector2(0.83, 0.2), Vector2(0.74, -0.57), Vector2(0.44, -0.81),
		Vector2(-0.44, -0.81), Vector2(-0.74, -0.57)], 0.18, 1.11, RUBBER, 0.12, IRON)
	_cast([Vector2(-0.73, -0.35), Vector2(0.73, -0.35), Vector2(0.69, -0.6), Vector2(0.39, -0.78),
		Vector2(-0.39, -0.78), Vector2(-0.69, -0.6)], 0.78, 1.39, OXIDE, 0.16, OCHRE)
	_cast([Vector2(-0.5, -0.47), Vector2(0.5, -0.47), Vector2(0.33, -0.69),
		Vector2(-0.33, -0.69)], 1.34, 1.43, IRON, 0.14, RIM)
	for slot in range(-2, 3):
		var center := 0.14 * slot
		_cast([Vector2(center - 0.04, 0.2), Vector2(center + 0.04, 0.2),
			Vector2(center + 0.04, -0.44), Vector2(center - 0.04, -0.44)], 1.1, 1.15, OCHRE)


func _hood() -> void:
	_bind(REAR, HOOD_WEIGHT)
	_cast([Vector2(-0.53, 1.17), Vector2(0.53, 1.17), Vector2(0.93, 0.91), Vector2(1.04, 0.44),
		Vector2(0.84, -0.1), Vector2(0.51, -0.3), Vector2(-0.51, -0.3), Vector2(-0.84, -0.1),
		Vector2(-1.04, 0.44), Vector2(-0.93, 0.91)], -0.76, 1.08, OXIDE, 0.2, OCHRE)
	_cast([Vector2(-0.87, 0.9), Vector2(0.87, 0.9), Vector2(0.94, 0.51), Vector2(0.72, 0.05),
		Vector2(-0.72, 0.05), Vector2(-0.94, 0.51)], 0.84, 1.2, RUBBER, 0.1, IRON)
	_cast([Vector2(-0.21, 1.23), Vector2(0.21, 1.23), Vector2(0.14, 0.78), Vector2(0.0, 0.58),
		Vector2(-0.14, 0.78)], -0.48, 1.15, IRON, 0.19, STEEL)
	_cast(_ring(0.0, -0.05, 0.59, 0.39), 0.88, 1.42, OCHRE, 0.2, BRASS)
	_cast(_ring(0.0, -0.05, 0.46, 0.26), 1.35, 1.56, IRON, 0.17, STEEL)
	for offset in [-0.19, 0.19]:
		_cast(_ring(offset, -0.05, 0.105, 0.16, 6), 1.55, 1.58, RUBBER)


func _brow() -> void:
	_cast([Vector2(0.58, 0.83), Vector2(0.98, 1.23), Vector2(1.19, 1.26),
		Vector2(1.04, 0.62), Vector2(0.86, 0.44)], -0.19, 0.76, IRON, 0.19, BRASS)
	_cast([Vector2(0.12, 0.65), Vector2(0.83, 0.89), Vector2(0.8, 0.51),
		Vector2(0.52, 0.3), Vector2(0.23, 0.34)], 1.18, 1.25, GLASS, 0.18, OXIDE)
	_cast(_ring(0.42, 0.53, 0.09, 0.14, 6), 1.24, 1.27, BONE)
	_cast([Vector2(0.04, 0.86), Vector2(0.51, 1.09), Vector2(0.93, 0.97), Vector2(0.98, 0.81),
		Vector2(0.15, 0.5)], 0.79, 1.31, OCHRE, 0.15, BRASS)
	_cast([Vector2(0.15, 0.58), Vector2(0.93, 0.87), Vector2(0.91, 0.79), Vector2(0.17, 0.51)],
		1.3, 1.325, RIM)
	_cast(_ring(0.72, 0.91, 0.063, 0.063, 6), 1.28, 1.33, IRON)


func _tusk() -> void:
	var last := PackedVector3Array()
	for section in [[0.48, -0.58, 1.19, 0.17], [0.66, -0.39, 1.37, 0.19],
			[0.78, -0.1, 1.44, 0.14], [0.83, 0.29, 1.42, 0.02]]:
		var ring := PackedVector3Array()
		for index in 6:
			var angle := TAU * index / 6.0
			ring.append(Vector3(section[0] + cos(angle) * section[3], section[1], section[2] + sin(angle) * section[3]))
		if not last.is_empty():
			_bridge(last, ring, BRASS if section[1] < -0.3 else BONE)
		last = ring
	_face(last, BONE)


func _gauntlet() -> void:
	_piston = true
	_cast([Vector2(0.92, 0.46), Vector2(1.28, 0.46), Vector2(0.79, -0.38),
		Vector2(0.43, -0.38)], 0.02, 0.48, STEEL, 0.23, IRON)
	_piston = false
	_cast(_ring(0.96, 0.03, 0.55, 0.47), -0.47, 0.62, IRON, 0.12, STEEL)
	_cast([Vector2(0.86, 0.58), Vector2(1.17, 0.78), Vector2(1.5, 0.65), Vector2(1.61, 0.17),
		Vector2(1.49, -0.33), Vector2(0.87, -0.33)], -0.72, 0.77, OXIDE, 0.15, BRASS)
	_cast([Vector2(0.91, 0.56), Vector2(1.19, 0.79), Vector2(1.53, 0.65),
		Vector2(1.62, 0.13), Vector2(1.47, -0.08), Vector2(0.9, 0.05)], -0.34, -0.13, IRON)
	_cast([Vector2(0.84, -0.21), Vector2(1.52, -0.21), Vector2(1.49, -0.5), Vector2(1.35, -0.6),
		Vector2(0.94, -0.6), Vector2(0.82, -0.51)], -0.63, 0.73, RUBBER, 0.18, STEEL)
	_cast(_ring(1.22, 0.22, 0.267, 0.27), 0.71, 0.88, IRON, 0.15, RIM)
	_cast(_ring(1.22, 0.22, 0.15, 0.15), 0.84, 0.94, BRASS, 0.28, OCHRE)
	for offset in [1.03, 1.25]:
		_cast([Vector2(offset, -0.27), Vector2(offset + 0.12, -0.27), Vector2(offset + 0.02, -0.5),
			Vector2(offset - 0.1, -0.5)], 0.72, 0.75, BONE)


func _bind(joint: int, weight := 1.0) -> void:
	_joint = joint
	_weight = weight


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
	normal.x *= _side
	for point in points:
		point.x *= _side
		_points.append(point)
		_normals.append(normal)
		_colors.append(Color.BLACK if paint == RIM else Color.WHITE)
		_uvs.append(Vector2(0.75 if paint == RIM else 0.25, (paint + 0.5) / FINISHES.size()))
		_joints.append_array([_joint, FEET, 0, 0])
		var influence := smoothstep(-0.38, 0.46, point.y) if _piston else _weight
		_weights.append_array([influence, 1.0 - influence, 0.0, 0.0])
	for offset in range(1, points.size() - 1):
		_indices.append(start)
		_indices.append(start + offset + int(_side < 0.0))
		_indices.append(start + offset + int(_side > 0.0))
