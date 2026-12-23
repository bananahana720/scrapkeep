extends SkeletonModifier3D

# Turns chest, neck and head after something while his animation goes on underneath.

const SHARES := {"chest": 0.18, "neck": 0.30, "head": 0.52}
const YAW_MAX := deg_to_rad(105.0)
const PITCH_MAX := deg_to_rad(28.0)
const RATE := 9.0

var target := Vector3.INF
var attention := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _weight := 0.0


func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	var head := rig.find_bone("head")
	if head < 0:
		return
	var ease_in := 1.0 - exp(-RATE * delta)
	_weight = lerpf(_weight, attention, ease_in)
	if target.is_finite():
		var way := rig.global_transform.affine_inverse() * target - rig.get_bone_global_pose(head).origin
		var flat := Vector2(way.x, way.z).length()
		# Behind his back he stops at his shoulder and does not swing round the other way.
		var yaw := atan2(-way.x, -way.z)
		if absf(yaw) > PI * 0.75 and signf(yaw) != signf(_yaw) and absf(_yaw) > 0.3:
			yaw = YAW_MAX * signf(_yaw)
		_yaw = lerpf(_yaw, clampf(yaw, -YAW_MAX, YAW_MAX), ease_in)
		_pitch = lerpf(_pitch, clampf(atan2(way.y, maxf(flat, 0.1)), -PITCH_MAX, PITCH_MAX), ease_in)
	if _weight < 0.002:
		return
	for bone_name in SHARES:
		var bone := rig.find_bone(bone_name)
		var share := float(SHARES[bone_name]) * _weight
		var turn := Basis(Vector3.UP, _yaw * share) * Basis(Vector3.RIGHT, _pitch * share)
		var pose := rig.get_bone_global_pose(bone)
		rig.set_bone_global_pose(bone, Transform3D(turn * pose.basis, pose.origin))
