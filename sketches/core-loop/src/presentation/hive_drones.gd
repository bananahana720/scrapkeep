extends RefCounted

# The small ones that fly round the hive have no solid: one in the air would stop the ball. So they give way. A drone in
# the ball's way slides aside along the hive, just far enough that the ball never rolls through it.
const Tuning := preload("res://src/movement/tuning.gd")
# From a drone's bone to its farthest corner.
const REACH := 0.6


static func give_way(skeleton: Skeleton3D, hive: Vector3, ball: Vector3) -> void:
	var clear := Tuning.RADIUS + REACH
	var to_drones := skeleton.global_transform.affine_inverse()
	var at := to_drones * ball
	var axis := (to_drones * hive) - at
	axis.y = 0.0
	axis = axis.normalized()
	for bone in skeleton.get_bone_count():
		if skeleton.get_bone_parent(bone) < 0:
			continue
		var pose := skeleton.get_bone_global_pose(bone)
		var off := pose.origin - at
		if off.length() >= clear or pose.basis.get_scale().x < 0.01:
			continue
		var along := axis * off.dot(axis)
		var aside := (off - along).normalized() if off.distance_to(along) > 0.01 else Vector3.UP
		pose.origin = at + along + aside * sqrt(clear * clear - along.length_squared())
		skeleton.set_bone_global_pose(bone, pose)
