extends "res://src/combat/salvage_cast.gd"

const HINGE := Vector3(0.71, 0.0, 0.0)
const EYELET := Vector3(0.02, 2.32, 0.16)
const NECK := Vector3(0.0, 0.67, 0.0)
const TRACK_PITCH := deg_to_rad(37.0)
const LOCK_ON := 2.14
const WHEEL_LEFT := Vector3(-0.69, -2.0, 0.0)
const WHEEL_RIGHT := Vector3(0.69, -2.0, 0.0)

var _lenses: Array[Vector2i] = []


class Rig extends Node3D:
	const SETTLED := 0.52

	var _left: MeshInstance3D
	var _right: MeshInstance3D
	var _band: MeshInstance3D
	var _tension := 0.0

	func _init(parts: Dictionary, paint: StandardMaterial3D) -> void:
		name = "LobberBarrel"
		position = Vector3(0.0, 1.45, -0.28)
		_left = _part("FlightLeft", parts.wing, paint)
		_right = _part("FlightRight", parts.wing, paint)
		_band = _part("SlingBand", parts.band, paint)

	func _part(label: String, mesh: Mesh, paint: StandardMaterial3D) -> MeshInstance3D:
		var part := MeshInstance3D.new()
		part.name = label
		part.mesh = mesh
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.set_meta("no_shadow", true)
		part.set_surface_override_material(0, paint)
		add_child(part)
		return part

	func spread(angle: float, pouch: Vector3, tension := 0.0) -> void:
		_right.transform = Transform3D(Basis(Vector3.BACK, -angle), HINGE)
		_left.transform = _right.transform.scaled(Vector3(-1.0, 1.0, 1.0))
		if _tension != tension:
			_tension = tension
			_right.set_blend_shape_value(0, tension)
			_left.set_blend_shape_value(0, tension)
		var pull := _right.transform * EYELET - pouch
		var rise := Vector3(0.0, pull.y, pull.z)
		var normal := Vector3.RIGHT.cross(rise).normalized()
		_band.transform = Transform3D(Basis(Vector3.RIGHT * pull.x, rise, normal), pouch)

	func rebound(age: float) -> float:
		var close := smoothstep(0.012, 0.185, age)
		var spring := smoothstep(0.185, 0.31, age)
		var ease := smoothstep(0.31, 0.445, age)
		return 0.98 - 1.07 * close + 0.39 * spring - 0.34 * ease + 0.04 * smoothstep(0.445, SETTLED, age)


func cart() -> ArrayMesh:
	_cast(_ring(0.0, -0.59, 1.09, 1.1, 12), -0.79, 0.68, IRON, 0.14, STEEL)
	_cast(_ring(0.0, -0.46, 0.91, 0.91, 12), -0.63, 0.81, OXIDE, 0.13, BRASS)
	for row in 3:
		var height := -0.38 - row * 0.25
		var reach := 0.66 - row * 0.1
		_cast([Vector2(-reach, height), Vector2(reach, height), Vector2(reach - 0.18, height - 0.23),
			Vector2(0.0, height - 0.34), Vector2(0.18 - reach, height - 0.23)],
			0.72, 0.96 - row * 0.05, BONE if row == 0 else TEAL, 0.2, IRON)
	var wheel_start := _points.size()
	for side in [-1.0, 1.0]:
		_side = side
		_wheel()
	var head_start := _points.size()
	_cast(_ring(0.0, 0.67, 1.18, 1.03, 12), -0.89, 0.55, OXIDE, 0.17, BRASS)
	_cast(_ring(0.0, 0.67, 1.1, 0.93, 12), 0.42, 0.72, RUBBER, 0.1, IRON)
	_cast([Vector2(-0.46, 1.62), Vector2(0.46, 1.62), Vector2(0.0, 0.82)],
		-0.45, 0.83, TEAL, 0.18, STEEL)
	for side in [-1.0, 1.0]:
		_side = side
		_mask()
	_side = 1.0
	_cast([Vector2(0.0, 0.71), Vector2(0.24, 0.43), Vector2(0.0, -0.06), Vector2(-0.24, 0.43)],
		0.72, 1.19, OCHRE, 0.66, BRASS)
	var tilt := Basis(Vector3.UP, deg_to_rad(43.0)) * Basis(Vector3.BACK, deg_to_rad(16.0))
	var tilted := _points.duplicate()
	var normals := _normals.duplicate()
	var bow := Basis(Vector3.RIGHT, deg_to_rad(21.0))
	var tucked := _points.duplicate()
	var bowed := _normals.duplicate()
	var gaze := Basis(Vector3.RIGHT, -TRACK_PITCH)
	var raised := _points.duplicate()
	var looking := _normals.duplicate()
	var listen := Basis(Vector3.UP, deg_to_rad(-26.0)) * Basis(Vector3.BACK, deg_to_rad(-34.0))
	var cocked := _points.duplicate()
	var angled := _normals.duplicate()
	for lens in _lenses:
		for index in range(lens.x, lens.y):
			cocked[index].x -= 0.11
			cocked[index].y = 0.71 + (_points[index].y - 0.66) * 0.68
	for index in wheel_start:
		tilted[index].y -= 0.38 * smoothstep(-1.7, -0.4, _points[index].y)
	for index in range(head_start, tilted.size()):
		tilted[index] = NECK + tilt * (_points[index] - NECK) + Vector3(0.0, -0.53, 0.13)
		normals[index] = tilt * _normals[index]
		tucked[index] = NECK + bow * (_points[index] - NECK) + Vector3(0.0, -0.3, 0.16)
		bowed[index] = bow * _normals[index]
		raised[index] = NECK + gaze * (_points[index] - NECK) + Vector3(0.0, 0.16, 0.18)
		looking[index] = gaze * _normals[index]
		cocked[index] = NECK + listen * (cocked[index] - NECK) + Vector3(-0.19, 0.14, 0.1)
		angled[index] = listen * _normals[index]
	var closed := _points.duplicate()
	for lens in _lenses:
		for index in range(lens.x, lens.y):
			closed[index].y = lerpf(_points[index].y, 0.66, 0.91)
	return _mesh(PackedInt32Array(), PackedFloat32Array(), {
		"Sight": _expression(tilted, normals), "Blink": _expression(closed, _normals),
		"Tuck": _expression(tucked, bowed), "Track": _expression(raised, looking),
		"Listen": _expression(cocked, angled)}, _bounce_light(false))


func _bounce_light(fork: bool) -> PackedVector2Array:
	var mask := PackedVector2Array()
	for index in _points.size():
		var point := _points[index]
		var normal := _normals[index]
		var strength: float
		if fork:
			strength = (1.0 - smoothstep(-0.14, 0.19, point.x)) * smoothstep(0.15, 0.85, point.y)
			strength *= 1.0 - smoothstep(1.45, 2.85, point.y)
			strength *= clampf(0.36 - normal.x, 0.12, 1.0)
		else:
			strength = smoothstep(0.89, 1.49, point.y) * clampf(0.34 + normal.y, 0.0, 1.0)
		mask.append(Vector2(0.01 + 0.98 * strength, 0.5))
	return mask


func _wheel() -> void:
	_cast(_ring(0.69, -1.47, 0.51, 0.53, 14), -0.78, 0.73, RUBBER, 0.11, IRON)
	_cast(_ring(0.69, -1.47, 0.35, 0.35, 10), 0.71, 0.8, IRON, 0.19, STEEL)
	_cast(_ring(0.69, -1.47, 0.18, 0.18, 6), 0.76, 0.86, OXIDE, 0.21, BRASS)
	for offset in [0.41, 0.63, 0.85]:
		_cast([Vector2(offset, -1.16), Vector2(offset + 0.17, -1.16), Vector2(offset + 0.08, -1.55),
			Vector2(offset - 0.05, -1.36)], 0.67, 0.97, BRASS, 0.25, OCHRE)
	_cast([Vector2(0.79, 0.23), Vector2(1.18, -0.12), Vector2(1.13, -0.99), Vector2(0.89, -0.76)],
		-0.6, 0.56, TEAL, 0.14, STEEL)


func _mask() -> void:
	_cast([Vector2(0.43, 1.21), Vector2(1.16, 1.99), Vector2(1.11, 0.72), Vector2(0.74, 0.3)],
		-0.62, 0.74, IRON, 0.19, TEAL)
	_cast(_ring(0.52, 0.64, 0.59, 0.69, 12), 0.43, 0.84, BONE, 0.14, BRASS)
	_cast(_ring(0.52, 0.69, 0.47, 0.52, 12), 0.81, 0.93, IRON, 0.18, OCHRE)
	_cast(_ring(0.52, 0.69, 0.38, 0.43, 12), 0.88, 0.97, RUBBER, 0.09, STEEL)
	var lens_start := _points.size()
	_cast(_ring(0.46, 0.66, 0.23, 0.3, 10), 0.93, 1.02, LENS, 0.18, TEAL)
	_cast(_ring(0.43, 0.65, 0.1, 0.19), 1.01, 1.04, RUBBER)
	_catchlight(Vector3(0.5, 0.754, 1.055), 0.085, LENS)
	_lenses.append(Vector2i(lens_start, _points.size()))
	_cast([Vector2(0.0, 1.18), Vector2(0.53, 1.43), Vector2(1.19, 1.79), Vector2(1.03, 1.26),
		Vector2(0.13, 0.86)], 0.54, 1.05, TEAL, 0.16, BRASS)
	_cast(_ring(0.84, 1.39, 0.09, 0.09, 6), 1.03, 1.1, IRON, 0.25, STEEL)


func wing() -> ArrayMesh:
	_cast(_ring(0.0, 0.0, 0.36, 0.36, 12), -0.43, 0.41, IRON, 0.14, BRASS)
	var spring_start := _points.size()
	for segment in 3:
		var base := 0.77 * segment
		_cast([Vector2(-0.23, base + 0.85), Vector2(0.25, base + 0.85),
			Vector2(0.22, base), Vector2(-0.19, base)], -0.22, 0.12, IRON, 0.12, STEEL)
	for index in 3:
		var root := 0.11 + index * 0.63
		_cast([Vector2(-0.12, root + 0.76), Vector2(0.46, root + 1.42), Vector2(0.41, root + 0.39),
			Vector2(0.05, root), Vector2(-0.16, root + 0.19)], -0.31, 0.23 + index * 0.03, TEAL, 0.18, BRASS)
	var tip_start := _points.size()
	_cast([Vector2(-0.2, 2.58), Vector2(0.38, 3.36), Vector2(0.39, 2.62), Vector2(-0.02, 2.18)],
		-0.24, 0.21, BONE, 0.22, BRASS)
	var socket_start := _points.size()
	_cast(_ring(EYELET.x, EYELET.y, 0.35, 0.35, 12), -0.4, 0.35, OXIDE, 0.2, BRASS)
	_cast(_ring(EYELET.x, EYELET.y, 0.22, 0.22, 10), 0.33, 0.42, IRON, 0.2, STEEL)
	_cast(_ring(EYELET.x, EYELET.y, 0.12, 0.12, 6), 0.4, 0.45, LENS)
	var bowed := _points.duplicate()
	var normals := _normals.duplicate()
	for index in range(spring_start, tip_start):
		var along := clampf(_points[index].y / EYELET.y, 0.0, 1.0)
		bowed[index] += Vector3(0.47, 0.0, -0.21) * sin(PI * along)
		normals[index] = Basis(Vector3.BACK, -0.56 * cos(PI * along)) * _normals[index]
	var bend := Basis(Vector3.BACK, 0.53)
	for index in range(tip_start, socket_start):
		bowed[index] = EYELET + bend * (_points[index] - EYELET)
		normals[index] = bend * _normals[index]
	return _mesh(PackedInt32Array(), PackedFloat32Array(), {"Flex": _expression(bowed, normals)}, _bounce_light(true))


func band() -> ArrayMesh:
	for side in [-1.0, 1.0]:
		_side = side
		_cast([Vector2(0.0, 0.07), Vector2(1.0, 1.07), Vector2(1.0, 0.93), Vector2(0.0, -0.07)],
			-0.09, 0.07, RUBBER)
		_cast([Vector2(0.0, 0.027), Vector2(1.0, 1.027), Vector2(1.0, 0.973), Vector2(0.0, -0.027)],
			0.065, 0.09, BRASS)
	return _mesh()
