extends "res://src/combat/salvage_cast.gd"

const BruteStride := preload("res://src/combat/brute_stride.gd")

const PORT := Vector3(0.205, -0.05, 1.59)
const BARE_EAR: Array[Vector2] = [Vector2(0.4, 0.7), Vector2(0.72, 1.2), Vector2(0.98, 1.3), Vector2(0.94, 0.72), Vector2(0.72, 0.42)]
# A leg moves with its boot up to here, with the pot from there, and its bright ram stretches in between. Each section is
# its height and its thickness.
const HOOD: Array[Vector2] = [Vector2(-0.53, 1.17), Vector2(0.53, 1.17), Vector2(0.93, 0.91), Vector2(1.04, 0.44),
	Vector2(0.84, -0.1), Vector2(0.51, -0.3), Vector2(-0.51, -0.3), Vector2(-0.84, -0.1), Vector2(-1.04, 0.44), Vector2(-0.93, 0.91)]
const HOOD_MIDDLE := Vector2(0.0, 0.44)
const LEG_FOOT := -0.5
const LEG_TOP := -0.35
const LEG: Array[Vector2] = [Vector2(-0.72, 0.26), Vector2(-0.5, 0.26), Vector2(-0.5, 0.15), Vector2(-0.35, 0.15),
	Vector2(-0.35, 0.24), Vector2(-0.1, 0.24)]
enum { FEET, REAR, LEFT_PAD, RIGHT_PAD }

# One cast piece: its outline and how deep it reaches, and which of the triangles are its own.
class Block:
	var first := 0
	var last := 0
	var joint := 0
	var stiff := true
	var back := 0.0
	var front := 0.0
	var outline := PackedVector2Array()

	# With `touching`, a point on the block's skin counts too.
	func holds(point: Vector3, touching: bool) -> bool:
		var slack := 0.0001 if touching else -0.0001
		if point.z < back - slack or point.z > front + slack:
			return false
		var way := 0.0
		for index in outline.size():
			var from := outline[index]
			var side := (outline[(index + 1) % outline.size()] - from).cross(Vector2(point.x, point.y) - from)
			if absf(side) <= 0.0001:
				if not touching:
					return false
			elif way * side < 0.0:
				return false
			else:
				way = side
		return true


var _blocks: Array[Block] = []
# The eyes and brows move by themselves, so nothing counts as hidden by them or behind them.
var _gazing := false
var _joints := PackedInt32Array()
var _weights := PackedFloat32Array()
var _joint: int = FEET
var _weight := 1.0
var _piston := false
# The boot of the leg that is being made.
var _boot := -1
var _eyes: Array[Vector3i] = []


class Snarl:
	const JAW := Vector3(0.0, -0.34, 0.49)
	const MUZZLE := Vector3(0.0, 0.03, 0.9)
	const CHEEK := Vector3(0.51, -0.51, 1.17)
	const EAR := Vector3(0.0, 0.66, 0.24)
	const JOINTS := [&"Mandible", &"Muzzle", &"CheekLeft", &"CheekRight", &"Ears"]
	var _rig: Skeleton3D
	var _jaw: int
	var _nose: int
	var _left: int
	var _right: int
	var _ears: int
	var _nose_rest: Vector3
	var _last_bite := 0.0
	var _last_nose := 0.0
	var _last_flare := 0.0
	var _last_ears := 0.0

	static func mount(rig: Skeleton3D, skin: Skin) -> void:
		var pivots := [JAW, MUZZLE, CHEEK * Vector3(-1, 1, 1), CHEEK, EAR]
		var rear := rig.find_bone(&"BruteRear")
		var local := rig.get_bone_global_rest(rear).affine_inverse()
		for index in JOINTS.size():
			var bone := rig.add_bone(JOINTS[index])
			var bind := Transform3D(Basis.IDENTITY, pivots[index])
			rig.set_bone_parent(bone, rear)
			rig.set_bone_rest(bone, local * bind)
			rig.reset_bone_pose(bone)
			skin.add_bind(bone, bind.affine_inverse())

	func _init(rig: Skeleton3D) -> void:
		_rig = rig
		_jaw = rig.find_bone(JOINTS[0])
		_nose = rig.find_bone(JOINTS[1])
		_nose_rest = rig.get_bone_rest(_nose).origin
		_left = rig.find_bone(JOINTS[2])
		_right = rig.find_bone(JOINTS[3])
		_ears = rig.find_bone(JOINTS[4])

	func load_up(rise: float, swing: float, strength: float) -> void:
		var bite := smoothstep(0.28, 0.94, rise) * (1.0 - smoothstep(0.12, 0.91, swing))
		var flare := smoothstep(0.58, 1.0, rise) * (1.0 - 0.4 * swing)
		_drive(bite * strength, (bite - 0.85 * swing) * strength, flare * strength, (0.35 * bite - swing) * strength)

	func plant(age: float, strength: float) -> void:
		var flare := 0.6 - 1.04 * smoothstep(0.0, 0.068, age) + 0.64 * smoothstep(0.068, 0.15, age)
		var ears := -1.0 + 1.8 * smoothstep(0.015, 0.106, age)
		_drive(0.0, -0.85 * strength, flare * strength, ears * strength)

	func release(age: float, strength: float) -> void:
		var breath := smoothstep(0.06, 0.21, age) - smoothstep(0.21, 0.44, age)
		var nose := -0.85 + 1.77 * smoothstep(0.11, 0.275, age) - 1.06 * smoothstep(0.275, 0.46, age) + 0.14 * smoothstep(0.46, 0.56, age)
		var ears := 0.88 - 1.70 * smoothstep(0.0, 0.15, age) + 1.34 * smoothstep(0.17, 0.35, age) - 0.52 * smoothstep(0.35, 0.55, age)
		var flare := 0.22 - 0.40 * smoothstep(0.0, 0.09, age) + 0.78 * smoothstep(0.11, 0.25, age) - 0.60 * smoothstep(0.26, 0.50, age)
		_drive(0.76 * breath * strength, nose * strength, flare * strength, ears * strength)

	func rest() -> void:
		if _last_bite != 0.0 or _last_nose != 0.0 or _last_flare != 0.0 or _last_ears != 0.0:
			_drive(0.0, 0.0, 0.0, 0.0)

	func nostril(side: float) -> Vector3:
		var muzzle := _rig.get_bone_global_pose(_nose)
		var point := PORT * Vector3(side, 1.0, 1.0)
		return muzzle * (point - MUZZLE)

	func _drive(bite: float, nose: float, flare: float, ears: float) -> void:
		if not is_equal_approx(ears, _last_ears):
			_rig.set_bone_pose_rotation(_ears, Quaternion(Vector3.RIGHT, ears * 0.62))
			_last_ears = ears
		if not is_equal_approx(bite, _last_bite):
			_rig.set_bone_pose_rotation(_jaw, Quaternion(Vector3.RIGHT, bite * 0.34))
			_last_bite = bite
		if not is_equal_approx(nose, _last_nose):
			_rig.set_bone_pose_position(_nose, _nose_rest + Vector3(0.0, 0.045, 0.22) * nose)
			_rig.set_bone_pose_rotation(_nose, Quaternion(Vector3.RIGHT, nose * -0.17))
			_last_nose = nose
		if not is_equal_approx(flare, _last_flare):
			_rig.set_bone_pose_rotation(_left, Quaternion(Vector3.BACK, flare * 0.42))
			_rig.set_bone_pose_rotation(_right, Quaternion(Vector3.BACK, flare * -0.42))
			_last_flare = flare


# Keep the shared cast dyes and bright claw inlays. The exposure coordinate
# doubles as a wear gradient from the brushed flats to polished steel edges.
static func boar_finishes(base: Color) -> Dictionary:
	var maps := finishes(base)
	var source: Image = maps.metal.get_image()
	var packed := Image.create_empty(64, source.get_height(), false, Image.FORMAT_RGBA8)
	for row in source.get_height():
		for column in packed.get_width():
			var finish := source.get_pixel(0, row)
			match row:
				OXIDE:
					finish = Color(0.36, 0.48, 0.10)
				BRASS:
					finish = Color(1.0, 0.11, 0.95)
				BONE:
					finish = Color(0.58, 0.17, 0.0)
				IRON:
					finish = Color(0.28, 0.60, 0.44)
				STEEL:
					finish = Color(1.0, lerpf(0.49, 0.21, smoothstep(5.0, 30.0, column)), 0.90)
				GLASS:
					finish = Color(0.66, 0.06, 0.0)
			packed.set_pixel(column, row, finish)
	maps.metal = ImageTexture.create_from_image(packed)
	# Pull the boar's main armor plates away from the orange-red sandstone floor:
	# deep cool forged-slate / gunmetal-crimson armor lets gold trim, ivory tusks, and fiery optics pop.
	var palette: Image = maps.palette
	var cool_oxide := Color("2b3c58").srgb_to_linear() / base.srgb_to_linear()
	var cool_ochre := Color("d48418").srgb_to_linear() / base.srgb_to_linear()
	for column in palette.get_width():
		var exposure := minf(column / 31.0, 1.0)
		var shade := lerpf(0.10, 1.94, exposure)
		var oxide_px := cool_oxide * (shade + smoothstep(0.64, 1.0, exposure) * 0.56 * 2.9)
		oxide_px.a = 1.0
		palette.set_pixel(column, OXIDE, oxide_px)
		var ochre_px := cool_ochre * (shade + smoothstep(0.64, 1.0, exposure) * 0.50 * 2.7)
		ochre_px.a = 1.0
		palette.set_pixel(column, OCHRE, ochre_px)
	maps.color = ImageTexture.create_from_image(palette)
	return maps


func build(rig: Skeleton3D, skin: Skin) -> ArrayMesh:
	var mandible := skin.get_bind_count()
	Snarl.mount(rig, skin)
	_buried_at = 0.7
	_jaw(mandible)
	_hood()
	_stern()
	_bind(mandible + 1)
	_snout()
	for side in [-1.0, 1.0]:
		_side = side
		_bind(mandible + 4)
		_brow()
		_bind(mandible + (2 if side < 0.0 else 3))
		_tusk()
		_bind(BruteStride.LEFT_BOOT if side < 0.0 else BruteStride.RIGHT_BOOT)
		_hoof()
		_bind(LEFT_PAD if side < 0.0 else RIGHT_PAD)
		_gauntlet()
	_drop_hidden()
	return worn(_mesh(_joints, _weights, {"Alert": _gaze(true), "Clench": _gaze(false)}))


func _gaze(alert: bool) -> Array:
	var points := _points.duplicate()
	var normals := _normals.duplicate()
	for span in _eyes:
		var side := signf(points[span.x].x)
		var pin := Vector3(side * 0.72, 0.91, 1.31)
		var hinge := Basis(Vector3.BACK, side * (-0.50 if alert else 0.24))
		var travel := Vector3(side * 0.09, 0.105, 0.0) if alert else Vector3(0.0, -0.135, 0.0)
		for index in range(span.x, span.y):
			var slit := 0.26 + 0.22 * absf(points[index].x)
			points[index].y = 0.54 + (points[index].y - 0.5) * 1.34 if alert else lerpf(points[index].y, slit, 0.35)
		for index in range(span.y, span.z):
			points[index] = pin + hinge * (points[index] - pin) + travel
			normals[index] = hinge * normals[index]
	return _expression(points, normals)


func _jaw(mandible: int) -> void:
	_cast([Vector2(-0.83, 0.2), Vector2(0.83, 0.2), Vector2(0.74, -0.57), Vector2(0.44, -0.81),
		Vector2(-0.44, -0.81), Vector2(-0.74, -0.57)], 0.18, 0.94, RUBBER, 0.12, IRON)
	_bind(mandible)
	_cast([Vector2(-0.73, -0.35), Vector2(0.73, -0.35), Vector2(0.69, -0.6), Vector2(0.39, -0.78),
		Vector2(-0.39, -0.78), Vector2(-0.69, -0.6)], 0.78, 1.39, OXIDE, 0.16, OCHRE)
	_cast([Vector2(-0.5, -0.47), Vector2(0.5, -0.47), Vector2(0.33, -0.69),
		Vector2(-0.33, -0.69)], 1.34, 1.43, IRON, 0.14, RIM)
	for center in [-0.32, 0.0, 0.32]:
		_cast([Vector2(center - 0.08, -0.17), Vector2(center + 0.08, -0.17),
			Vector2(center + 0.13, -0.43), Vector2(center - 0.13, -0.43)], 1.12, 1.32, BONE)


func _hood() -> void:
	_bind(REAR)
	_cast(HOOD, -0.76, 1.08, OXIDE, 0.2, OCHRE)
	_cast([Vector2(-0.87, 0.9), Vector2(0.87, 0.9), Vector2(0.94, 0.51), Vector2(0.72, 0.05),
		Vector2(-0.72, 0.05), Vector2(-0.94, 0.51)], 0.84, 1.2, RUBBER, 0.1, IRON)
	_cast([Vector2(-0.21, 1.23), Vector2(0.21, 1.23), Vector2(0.14, 0.78), Vector2(0.0, 0.58),
		Vector2(-0.14, 0.78)], -0.48, 1.15, IRON, 0.19, STEEL)


# What is seen once the ball is past it: a hoop round the back of the hood, and a riveted lid with its louvres.
func _stern() -> void:
	var hoop: Array[Vector2] = []
	for point: Vector2 in HOOD:
		hoop.append(HOOD_MIDDLE + (point - HOOD_MIDDLE) * 1.06)
	_cast(hoop, -0.8, -0.62, IRON)
	_cast([Vector2(-0.4, 0.87), Vector2(0.4, 0.87), Vector2(0.64, 0.44), Vector2(0.4, 0.01),
		Vector2(-0.4, 0.01), Vector2(-0.64, 0.44)], -0.9, -0.79, OXIDE)
	for row in 3:
		var high := 0.68 - 0.18 * row
		_face([Vector3(-0.3, high - 0.09, -0.905), Vector3(0.3, high - 0.09, -0.905), Vector3(0.3, high, -0.905), Vector3(-0.3, high, -0.905)], RUBBER)
	for rivet: Vector2 in [Vector2(0.68, 0.79), Vector2(0.68, 0.09), Vector2(-0.68, 0.79), Vector2(-0.68, 0.09)]:
		var head := PackedVector3Array()
		for point in _ring(rivet.x, rivet.y, 0.075, 0.075, 5):
			var _took := head.append(Vector3(point.x, point.y, -0.815))
		head.reverse()
		_face(head, BRASS)


func _snout() -> void:
	for center in [-0.405, -0.135, 0.135, 0.405]:
		var tip := -0.55 if absf(center) > 0.3 else -0.46
		_cast([Vector2(center - 0.126, -0.14), Vector2(center + 0.126, -0.14),
			Vector2(center + 0.065, tip), Vector2(center - 0.065, tip)], 1.15, 1.37, BONE)
	_cast(_ring(0.0, -0.05, 0.59, 0.39), 0.88, 1.42, OCHRE, 0.2, BRASS)
	_cast(_ring(0.0, -0.05, 0.46, 0.26), 1.35, 1.56, IRON, 0.17, STEEL)
	for offset in [-PORT.x, PORT.x]:
		_cast(_ring(offset, PORT.y, 0.124, 0.17, 6), 1.55, PORT.z, RUBBER)


# The ears of the machine inside, a size smaller than those of its armour: they stay when the armour goes, so that it
# is seen to be the same boar. They leave the pot's front free. After build(), which binds their joint last.
func bare_ears(skin: Skin) -> ArrayMesh:
	_bind(skin.get_bind_count() - 1)
	for side: float in [-1.0, 1.0]:
		_side = side
		_cast(BARE_EAR, -0.16, 0.42, IRON, 0.15, BRASS)
		_leg()
	return worn(_mesh(_joints, _weights))


# A bright ram between a dark cuff and a dark sleeve, from the boot up into the pot. The armour hid that the pot rears off its boots: without
# it the legs are seen to reach.
func _leg() -> void:
	_boot = BruteStride.LEFT_BOOT if _side < 0.0 else BruteStride.RIGHT_BOOT
	var last := PackedVector3Array()
	for section in LEG:
		var ring := PackedVector3Array()
		for index in 8:
			var angle := TAU * index / 8.0
			var _full := ring.append(Vector3(0.34 + cos(angle) * section.y, section.x, sin(angle) * section.y))
		if not last.is_empty():
			_bridge(last, ring, STEEL if section == LEG[3] else RUBBER)
		last = ring
	_boot = -1


func _brow() -> void:
	_cast([Vector2(0.58, 0.83), Vector2(0.98, 1.23), Vector2(1.19, 1.26),
		Vector2(1.04, 0.62), Vector2(0.86, 0.44)], -0.19, 0.76, IRON, 0.19, BRASS)
	_bind(REAR)
	_gazing = true
	var lens := _points.size()
	_cast([Vector2(0.12, 0.65), Vector2(0.83, 0.89), Vector2(0.8, 0.51),
		Vector2(0.52, 0.3), Vector2(0.23, 0.34)], 1.18, 1.26, GLASS, 0.18, OXIDE)
	_cast(_ring(0.44, 0.56, 0.115, 0.16, 6), 1.25, 1.30, BONE)
	var brow := _points.size()
	_cast([Vector2(0.04, 0.86), Vector2(0.51, 1.09), Vector2(0.93, 0.97), Vector2(0.98, 0.81),
		Vector2(0.15, 0.5)], 0.79, 1.31, OCHRE, 0.15, BRASS)
	_cast([Vector2(0.15, 0.58), Vector2(0.93, 0.87), Vector2(0.91, 0.79), Vector2(0.17, 0.51)],
		1.3, 1.325, RIM)
	_cast(_ring(0.72, 0.91, 0.063, 0.063, 6), 1.28, 1.33, IRON)
	_eyes.append(Vector3i(lens, brow, _points.size()))
	_gazing = false


func _tusk() -> void:
	_cast([Vector2(0.52, -0.25), Vector2(0.99, 0.07), Vector2(1.07, -0.24),
		Vector2(0.67, -0.59), Vector2(0.46, -0.55)], 0.75, 1.26, OXIDE, 0.24, BRASS)
	var last := PackedVector3Array()
	for section in [[0.48, -0.58, 1.19, 0.17], [0.66, -0.39, 1.37, 0.19],
			[0.78, -0.1, 1.44, 0.14], [0.83, 0.29, 1.42, 0.02]]:
		var ring := PackedVector3Array()
		for index in 6:
			var angle := TAU * index / 6.0
			ring.append(Vector3(section[0] + cos(angle) * section[3], section[1], section[2] + sin(angle) * section[3]))
		if not last.is_empty():
			_bridge(last, ring, BRASS if section[1] < -0.3 else STEEL)
		last = ring
	_face(last, STEEL)


func _hoof() -> void:
	_cast([Vector2(0.37, -0.32), Vector2(0.91, -0.39), Vector2(1.09, -1.0),
		Vector2(0.36, -1.0)], -0.48, 1.04, RUBBER, 0.17, IRON)
	for claw in 2:
		var toe := 0.41 + 0.4 * claw
		_cast([Vector2(toe + 0.06, -0.63), Vector2(toe + 0.29, -0.65), Vector2(toe + 0.37, -1.1),
			Vector2(toe, -1.1)], -0.39, 1.51 - 0.15 * claw, IRON, 0.25, OCHRE)


func _gauntlet() -> void:
	_piston = true
	_cast([Vector2(0.84, 0.46), Vector2(1.38, 0.46), Vector2(0.79, -0.38),
		Vector2(0.43, -0.38)], -0.02, 0.52, STEEL, 0.23, IRON)
	_piston = false
	_cast(_ring(1.02, 0.03, 0.64, 0.48), -0.49, 0.72, IRON, 0.12, STEEL)
	_cast([Vector2(0.96, 0.58), Vector2(1.27, 0.78), Vector2(1.60, 0.65), Vector2(1.71, 0.17),
		Vector2(1.59, -0.33), Vector2(0.97, -0.33)], -0.62, 0.87, OXIDE, 0.15, BRASS)
	_cast([Vector2(1.01, 0.56), Vector2(1.29, 0.79), Vector2(1.63, 0.65),
		Vector2(1.72, 0.13), Vector2(1.57, -0.08), Vector2(1.00, 0.05)], -0.24, -0.03, IRON)
	_cast([Vector2(0.94, -0.04), Vector2(1.62, -0.04), Vector2(1.59, -0.5), Vector2(1.45, -0.6),
		Vector2(1.04, -0.6), Vector2(0.92, -0.51)], -0.53, 0.96, RUBBER, 0.18, STEEL)
	_cast(_ring(1.32, 0.22, 0.267, 0.27, 6), 0.81, 0.98, IRON, 0.15, RIM)
	_cast(_ring(1.32, 0.22, 0.15, 0.15, 6), 0.94, 1.04, BRASS, 0.28, OCHRE)
	for offset in [1.13, 1.35]:
		_cast([Vector2(offset, -0.1), Vector2(offset + 0.14, -0.1), Vector2(offset + 0.02, -0.5),
			Vector2(offset - 0.12, -0.5)], 0.94, 0.98, BONE)


func _cast(outline: Array[Vector2], back: float, front: float, paint: int, bevel := 0.0, edge: int = STEEL) -> void:
	var block := Block.new()
	block.first = _indices.size()
	block.joint = _joint
	block.stiff = not _piston and not _gazing and _weight >= 1.0
	block.back = back
	block.front = front - bevel * 0.42
	for point in outline:
		var _took := block.outline.append(Vector2(point.x * _side, point.y))
	super(outline, back, front, paint, bevel, edge)
	block.last = _indices.size()
	_blocks.append(block)


# What lies inside another block on the same joint is never seen, so it is not drawn. That pays for the hoops and the lid.
func _drop_hidden() -> void:
	var kept := PackedInt32Array()
	var at := 0
	for own in _blocks:
		kept.append_array(_indices.slice(at, own.first))
		for first in range(own.first, own.last, 3):
			if not _hides(own, first):
				kept.append_array(_indices.slice(first, first + 3))
		at = own.last
	kept.append_array(_indices.slice(at))
	_indices = kept


func _hides(own: Block, first: int) -> bool:
	var a := _points[_indices[first]]
	var b := _points[_indices[first + 1]]
	var c := _points[_indices[first + 2]]
	for other in _blocks:
		if other != own and other.stiff and own.stiff and other.joint == own.joint and other.holds((a + b + c) / 3.0, false) \
				and other.holds(a, true) and other.holds(b, true) and other.holds(c, true):
			return true
	return false


func _bind(joint: int, weight := 1.0) -> void:
	_joint = joint
	_weight = weight


func _face(points: PackedVector3Array, paint: int) -> void:
	super(points, paint)
	if _boot >= 0:
		for point in points:
			var up := clampf(inverse_lerp(LEG_FOOT, LEG_TOP, point.y), 0.0, 1.0)
			_joints.append_array([REAR, _boot, 0, 0])
			_weights.append_array([up, 1.0 - up, 0.0, 0.0])
		return
	for point in points:
		_joints.append_array([_joint, FEET, 0, 0])
		var influence := smoothstep(-0.38, 0.46, point.y) if _piston else _weight
		_weights.append_array([influence, 1.0 - influence, 0.0, 0.0])
