extends "res://src/combat/planted_stride.gd"

const STEP := 0.84
const SOLES := [Vector3(-0.76, -1.1, 0.1), Vector3(0.76, -1.1, 0.1)]
const JOINTS := [&"HoofLeft", &"HoofRight"]
const LEFT_BOOT := 4
const RIGHT_BOOT := 5

var _rig: Skeleton3D
var _bones: Array[int] = []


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
	super(SOLES, STEP, 0.4, Vector2(0.245, 0.23))
	_rig = rig
	for joint in JOINTS:
		_bones.append(rig.find_bone(joint))


func sole(index: int) -> Vector3:
	return _rig.get_bone_pose_position(_bones[index]) + Vector3.BACK * 0.42


func _place(index: int, point: Vector3, roll: float) -> void:
	_rig.set_bone_pose_position(_bones[index], point)
	_rig.set_bone_pose_rotation(_bones[index], Quaternion(Vector3.RIGHT, 0.24 * roll))
