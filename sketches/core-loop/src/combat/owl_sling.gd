extends "res://src/combat/salvage_cast.gd"

const DRAW := 1.32
const HINGE := Vector3(0.71, 0.0, 0.0)
const EYELET := Vector3(0.02, 2.32, 0.16)
const NECK := Vector3(0.0, 0.67, 0.0)
const TRACK_PITCH := deg_to_rad(37.0)
const WHEEL_LEFT := Vector3(-0.69, -2.0, 0.0)
const WHEEL_RIGHT := Vector3(0.69, -2.0, 0.0)

var _lenses: Array[Vector2i] = []


class Rig extends Node3D:
	const SETTLED := 0.52

	var _hinges := Skeleton3D.new()
	var _band: MeshInstance3D
	var _cup: MeshInstance3D

	func _init(parts: Dictionary, paint: StandardMaterial3D) -> void:
		name = "LobberBarrel"
		position = Vector3(0.0, 1.45, -0.28)
		_hinges.name = "WingHinges"
		add_child(_hinges)
		_hinges.add_bone("FlightRight")
		_hinges.add_bone("FlightLeft")
		_hinges.set_bone_rest(0, Transform3D(Basis.IDENTITY, HINGE))
		_hinges.set_bone_rest(1, Transform3D(Basis.IDENTITY, -HINGE))
		var wings := _part("Wings", parts.wings, paint)
		wings.skeleton = wings.get_path_to(_hinges)
		wings.skin = _hinges.create_skin_from_rest_transforms()
		_band = _part("SlingBand", parts.band, paint)
		_cup = _part("SteelCradle", parts.cup, paint)

	func _part(label: String, mesh: Mesh, paint: StandardMaterial3D) -> MeshInstance3D:
		var part := MeshInstance3D.new()
		part.name = label
		part.mesh = mesh
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.set_meta("no_shadow", true)
		part.set_surface_override_material(0, paint)
		add_child(part)
		return part

	func spread(angle: float, pouch: Vector3, swell := 1.0, opened := 0.0, squat := 0.0) -> void:
		var sweep := clampf(angle / DRAW, -0.2, 1.2)
		var wing_turn := Basis(Vector3.UP, -0.10 * sweep) \
			* Basis(Vector3.RIGHT, 0.22 * sweep) \
			* Basis(Vector3.BACK, -angle * (1.0 + 0.05 * maxf(0.0, sweep)))
		var right := Transform3D(wing_turn, HINGE + basis.inverse() * Vector3.DOWN * (0.78 * squat))
		_hinges.set_bone_pose(0, right)
		_hinges.set_bone_pose(1, Transform3D(Basis.FLIP_X * wing_turn * Basis.FLIP_X, Basis.FLIP_X * right.origin))
		_cup.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * swell), pouch)
		_cup.set_blend_shape_value(0, opened)
		var pull := right * EYELET - pouch
		var rise := Vector3(0.0, pull.y, pull.z)
		var normal := Vector3.RIGHT.cross(rise).normalized()
		_band.transform = Transform3D(Basis(Vector3.RIGHT * pull.x, rise, normal), pouch)

	func rebound(age: float) -> float:
		var close := smoothstep(0.012, 0.185, age)
		var spring := smoothstep(0.185, 0.31, age)
		var ease := smoothstep(0.31, 0.445, age)
		return DRAW - (DRAW + 0.09) * close + 0.39 * spring - 0.34 * ease + 0.04 * smoothstep(0.445, SETTLED, age)


static func owl_finishes(base: Color) -> Dictionary:
	var maps := finishes(base)
	var surface: Image = maps.metal.get_image()
	surface.set_pixel(0, TEAL, Color(0.64, 0.30, 0.28))
	surface.set_pixel(0, OXIDE, Color(0.54, 0.44, 0.14))
	surface.set_pixel(0, BRASS, Color(1.0, 0.11, 0.95))
	surface.set_pixel(0, BONE, Color(0.58, 0.17, 0.0))
	surface.set_pixel(0, IRON, Color(0.28, 0.58, 0.46))
	surface.set_pixel(0, STEEL, Color(1.0, 0.12, 0.88))
	surface.set_pixel(0, LENS, Color(0.76, 0.06, 0.0))
	maps.metal.update(surface)
	# Deepen owl chest/head shell to cool slate-navy + crisp cerulean-teal so it pops off warm canyon sandstone.
	var palette: Image = maps.palette
	var cool_oxide := Color("283e5e").srgb_to_linear() / base.srgb_to_linear()
	var vivid_teal := Color("12d2dc").srgb_to_linear() / base.srgb_to_linear()
	for column in palette.get_width():
		var exposure := minf(column / 31.0, 1.0)
		var shade := lerpf(0.10, 1.92, exposure)
		var ox := cool_oxide * (shade + smoothstep(0.68, 1.0, exposure) * 0.34 * 2.8)
		ox.a = 1.0
		palette.set_pixel(column, OXIDE, ox)
		var tl := vivid_teal * (shade + smoothstep(0.68, 1.0, exposure) * 0.48 * 2.8)
		tl.a = 1.0
		palette.set_pixel(column, TEAL, tl)
	maps.color = ImageTexture.create_from_image(palette)
	return maps


func cradle() -> ArrayMesh:
	for side in [-1.0, 1.0]:
		_side = side
		_cast([Vector2(0.0, -0.46), Vector2(0.35, -0.35), Vector2(0.54, -0.08),
			Vector2(0.64, -0.13), Vector2(0.46, -0.5), Vector2(0.0, -0.64)], -0.18, 0.19, STEEL, 0.22, IRON)
		_cast(_ring(0.42, -0.41, 0.09, 0.09), 0.18, 0.23, BRASS, 0.24, IRON)
	var open := _points.duplicate()
	var normals := _normals.duplicate()
	for index in open.size():
		var turn := Basis(Vector3.BACK, -signf(open[index].x) * 0.74)
		var pin := Vector3(0.0, -0.55, 0.0)
		open[index] = pin + turn * (open[index] - pin)
		normals[index] = turn * normals[index]
	return _mesh(PackedInt32Array(), PackedFloat32Array(), {"Open": _expression(open, normals)})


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
	var squat := _points.duplicate()
	for index in wheel_start:
		squat[index].y -= 0.72 * smoothstep(-1.7, -0.32, _points[index].y)
	for index in range(head_start, tilted.size()):
		squat[index] += Vector3(0.0, -0.94, 0.28)
		tilted[index] = NECK + tilt * (_points[index] - NECK)
		normals[index] = tilt * _normals[index]
		tucked[index] = NECK + bow * (_points[index] - NECK) + Vector3(0.0, -0.3, 0.16)
		bowed[index] = bow * _normals[index]
		raised[index] = NECK + gaze * (_points[index] - NECK) + Vector3(0.0, 0.16, 0.18)
		looking[index] = gaze * _normals[index]
	var closed := _points.duplicate()
	for lens in _lenses:
		for index in range(lens.x, lens.y):
			closed[index].y = lerpf(_points[index].y, 0.66, 0.91)
	return _mesh(PackedInt32Array(), PackedFloat32Array(), {
		"Sight": _expression(tilted, normals), "Blink": _expression(closed, _normals),
		"Tuck": _expression(tucked, bowed), "Track": _expression(raised, looking),
		"Squat": _expression(squat, _normals)}, _bounce_light(false))


func _bounce_light(fork: bool) -> PackedVector2Array:
	var mask := PackedVector2Array()
	for index in _points.size():
		var point := _points[index]
		var normal := _normals[index]
		var strength: float
		if fork:
			normal.x *= signf(point.x)
			point.x = absf(point.x) - HINGE.x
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
	_cast(_ring(0.46, 0.66, 0.28, 0.34, 12), 0.93, 1.06, LENS, 0.22, TEAL)
	_cast(_ring(0.44, 0.65, 0.16, 0.22, 10), 1.03, 1.08, IRON, 0.16, TEAL)
	_cast(_ring(0.43, 0.65, 0.10, 0.17, 8), 1.06, 1.10, RUBBER)
	_cast(_ring(0.55, 0.80, 0.092, 0.092, 8), 1.08, 1.12, BONE)
	_cast(_ring(0.37, 0.54, 0.044, 0.044, 6), 1.08, 1.11, BONE)
	_lenses.append(Vector2i(lens_start, _points.size()))
	_cast([Vector2(0.0, 1.18), Vector2(0.53, 1.43), Vector2(1.19, 1.79), Vector2(1.03, 1.26),
		Vector2(0.13, 0.86)], 0.54, 1.05, TEAL, 0.16, BRASS)
	_cast(_ring(0.84, 1.39, 0.09, 0.09, 6), 1.03, 1.1, IRON, 0.25, STEEL)


# Both wings share one surface. Bind each half rigidly to its own hinge.
func wings() -> ArrayMesh:
	var joints := PackedInt32Array()
	var weights := PackedFloat32Array()
	for bone in 2:
		_side = 1.0 if bone == 0 else -1.0
		var start := _points.size()
		_wing()
		for index in range(start, _points.size()):
			_points[index] += HINGE * _side
			joints.append_array([bone, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
	return _mesh(joints, weights, {}, _bounce_light(true))


func _wing() -> void:
	_cast(_ring(0.0, 0.0, 0.36, 0.36, 12), -0.43, 0.41, IRON, 0.14, BRASS)
	_cast([Vector2(-0.23, 2.41), Vector2(0.28, 2.56), Vector2(0.22, -0.09), Vector2(-0.19, -0.09)],
		-0.22, 0.12, STEEL, 0.12, IRON)
	for index in 3:
		var root := 0.11 + index * 0.63
		_cast([Vector2(-0.12, root + 0.76), Vector2(0.46, root + 1.42), Vector2(0.41, root + 0.39),
			Vector2(0.05, root), Vector2(-0.16, root + 0.19)], -0.31, 0.23 + index * 0.03, TEAL, 0.18, BRASS)
	_cast([Vector2(-0.2, 2.58), Vector2(0.38, 3.36), Vector2(0.39, 2.62), Vector2(-0.02, 2.18)],
		-0.24, 0.21, BONE, 0.22, BRASS)
	_cast(_ring(EYELET.x, EYELET.y, 0.35, 0.35, 12), -0.4, 0.35, OXIDE, 0.2, BRASS)
	_cast(_ring(EYELET.x, EYELET.y, 0.22, 0.22, 10), 0.33, 0.42, IRON, 0.2, STEEL)
	_cast(_ring(EYELET.x, EYELET.y, 0.12, 0.12, 6), 0.4, 0.45, LENS)


func band() -> ArrayMesh:
	for side in [-1.0, 1.0]:
		_side = side
		_cast([Vector2(0.0, 0.07), Vector2(1.0, 1.07), Vector2(1.0, 0.93), Vector2(0.0, -0.07)],
			-0.09, 0.07, RUBBER)
		_cast([Vector2(0.0, 0.027), Vector2(1.0, 1.027), Vector2(1.0, 0.973), Vector2(0.0, -0.027)],
			0.065, 0.09, BRASS)
	return _mesh()
