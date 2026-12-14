extends RefCounted

const STEP := 0.84
const SOLES := [Vector3(-0.52, -1.1, 0.1), Vector3(0.52, -1.1, 0.1)]
const JOINTS := [&"HoofLeft", &"HoofRight"]
const LEFT_BOOT := 4
const RIGHT_BOOT := 5

var weight := Vector3.ZERO
var _rig: Skeleton3D
var _bones: Array[int] = []
var _anchors := [Vector3.ZERO, Vector3.ZERO]
var _phase := 0.5
var _mix := 0.0
var _heading := Vector3.ZERO


static func split_boots(source: Mesh, rig: Skeleton3D, skin: Skin) -> ArrayMesh:
	for index in JOINTS.size():
		var bone := rig.add_bone(JOINTS[index])
		var rest := Transform3D(Basis.IDENTITY, SOLES[index])
		rig.set_bone_rest(bone, rest)
		rig.reset_bone_pose(bone)
		skin.add_bind(bone, rest.affine_inverse())
	var body := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for slot in joints.size():
			if joints[slot] == 0 and weights[slot] > 0.0:
				joints[slot] = LEFT_BOOT if vertices[slot >> 2].x < 0.0 else RIGHT_BOOT
		arrays[Mesh.ARRAY_BONES] = joints
		body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		body.surface_set_material(surface, source.surface_get_material(surface))
	return body


func _init(rig: Skeleton3D) -> void:
	_rig = rig
	for joint in JOINTS:
		_bones.append(rig.find_bone(joint))


func reset() -> void:
	weight = Vector3.ZERO
	_mix = 0.0
	_phase = 0.5
	_heading = Vector3.ZERO
	for bone in _bones:
		_rig.reset_bone_pose(bone)


func advance(delta: float, motion: Vector3, frame: Transform3D, amount: float) -> void:
	motion.y = 0.0
	var distance := motion.length()
	if distance < 0.0001 or distance > STEP:
		amount = 0.0
	if _mix == 0.0 and amount == 0.0:
		return
	if _mix == 0.0:
		for index in 2:
			_anchors[index] = frame * SOLES[index] - motion
	_mix = move_toward(_mix, amount, delta * 9.0)
	if _mix == 0.0:
		reset()
		return
	var travel := distance / STEP if amount > 0.0 else 0.0
	if travel > 0.0:
		_heading = motion / distance
	_phase = fmod(_phase + travel, 2.0)
	var sway := sin(PI * _phase) * _mix
	weight = Vector3(-0.18 * sway, 0.115 * absf(sway), 0.0)
	var inverse := frame.affine_inverse()
	for index in 2:
		var phase := fmod(_phase + index, 2.0)
		var sole: Vector3 = frame * SOLES[index]
		var anchor: Vector3 = _anchors[index]
		if phase < travel:
			anchor = sole + _heading * STEP * (0.5 - phase)
			_anchors[index] = anchor
		var swing := clampf(phase - 1.0, 0.0, 1.0)
		if swing > 0.0:
			var landing := sole + _heading * STEP * (1.5 - swing)
			anchor = anchor.lerp(landing, smoothstep(0.0, 1.0, swing))
		anchor.y = sole.y + 0.345 * sin(PI * swing)
		var offset: Vector3 = (inverse * anchor - SOLES[index]).limit_length(0.61)
		_rig.set_bone_pose_position(_bones[index], SOLES[index] + offset * _mix)
		_rig.set_bone_pose_rotation(_bones[index], Quaternion(Vector3.RIGHT, 0.19 * sin(TAU * swing) * _mix))
