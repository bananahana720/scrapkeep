extends "res://src/combat/salvage_cast.gd"

const BruteStride := preload("res://src/combat/brute_stride.gd")

const HOOD_WEIGHT := 0.68
enum { FEET, REAR, LEFT_PAD, RIGHT_PAD }

var _joints := PackedInt32Array()
var _weights := PackedFloat32Array()
var _joint := FEET
var _weight := 1.0
var _piston := false
var _eyes: Array[Vector3i] = []


func build() -> ArrayMesh:
	_buried_at = 0.7
	_jaw()
	_hood()
	for side in [-1.0, 1.0]:
		_side = side
		_bind(REAR, HOOD_WEIGHT)
		_brow()
		_bind(FEET)
		_tusk()
		_bind(BruteStride.LEFT_BOOT if side < 0.0 else BruteStride.RIGHT_BOOT)
		_hoof()
		_bind(LEFT_PAD if side < 0.0 else RIGHT_PAD)
		_gauntlet()
	return _mesh(_joints, _weights, {"Alert": _gaze(true), "Clench": _gaze(false)})


func _gaze(alert: bool) -> Array:
	var points := _points.duplicate()
	var normals := _normals.duplicate()
	for span in _eyes:
		var side := signf(points[span.x].x)
		var pin := Vector3(side * 0.72, 0.91, 1.31)
		var hinge := Basis(Vector3.BACK, side * (-0.42 if alert else 0.17))
		var travel := Vector3(side * 0.09, 0.095, 0.0) if alert else Vector3(0.0, -0.19, 0.0)
		for index in range(span.x, span.y):
			var slit := 0.26 + 0.22 * absf(points[index].x)
			points[index].y = 0.54 + (points[index].y - 0.5) * 1.34 if alert else lerpf(points[index].y, slit, 0.96)
		for index in range(span.y, span.z):
			points[index] = pin + hinge * (points[index] - pin) + travel
			normals[index] = hinge * normals[index]
	return _expression(points, normals)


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
	var lens := _points.size()
	_cast([Vector2(0.12, 0.65), Vector2(0.83, 0.89), Vector2(0.8, 0.51),
		Vector2(0.52, 0.3), Vector2(0.23, 0.34)], 1.18, 1.25, GLASS, 0.18, OXIDE)
	_cast(_ring(0.42, 0.53, 0.09, 0.14, 6), 1.24, 1.27, BONE)
	var brow := _points.size()
	_cast([Vector2(0.04, 0.86), Vector2(0.51, 1.09), Vector2(0.93, 0.97), Vector2(0.98, 0.81),
		Vector2(0.15, 0.5)], 0.79, 1.31, OCHRE, 0.15, BRASS)
	_cast([Vector2(0.15, 0.58), Vector2(0.93, 0.87), Vector2(0.91, 0.79), Vector2(0.17, 0.51)],
		1.3, 1.325, RIM)
	_cast(_ring(0.72, 0.91, 0.063, 0.063, 6), 1.28, 1.33, IRON)
	_eyes.append(Vector3i(lens, brow, _points.size()))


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


func _hoof() -> void:
	_cast([Vector2(0.32, -0.44), Vector2(0.77, -0.46), Vector2(0.92, -0.97),
		Vector2(0.22, -0.97)], -0.48, 0.88, RUBBER, 0.17, IRON)
	for toe in [0.2, 0.6]:
		_cast([Vector2(toe + 0.07, -0.75), Vector2(toe + 0.31, -0.75), Vector2(toe + 0.38, -1.1),
			Vector2(toe, -1.1)], -0.39, 1.18, IRON, 0.23, BRASS)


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
	_cast([Vector2(0.84, -0.04), Vector2(1.52, -0.04), Vector2(1.49, -0.5), Vector2(1.35, -0.6),
		Vector2(0.94, -0.6), Vector2(0.82, -0.51)], -0.63, 0.86, RUBBER, 0.18, STEEL)
	_cast(_ring(1.22, 0.22, 0.267, 0.27, 6), 0.71, 0.88, IRON, 0.15, RIM)
	_cast(_ring(1.22, 0.22, 0.15, 0.15, 6), 0.84, 0.94, BRASS, 0.28, OCHRE)
	for offset in [1.03, 1.25]:
		_cast([Vector2(offset, -0.1), Vector2(offset + 0.14, -0.1), Vector2(offset + 0.02, -0.5),
			Vector2(offset - 0.12, -0.5)], 0.84, 0.88, BONE)


func _bind(joint: int, weight := 1.0) -> void:
	_joint = joint
	_weight = weight


func _face(points: PackedVector3Array, paint: int) -> void:
	super(points, paint)
	for point in points:
		_joints.append_array([_joint, FEET, 0, 0])
		var influence := smoothstep(-0.38, 0.46, point.y) if _piston else _weight
		_weights.append_array([influence, 1.0 - influence, 0.0, 0.0])
