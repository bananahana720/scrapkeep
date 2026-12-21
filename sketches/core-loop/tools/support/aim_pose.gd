extends RefCounted


# A hand-aimed shot needs the same pose for the rendered lens and the unshaken
# sight read by aim_origin() and aim_forward() on the next physics tick.
static func point(camera, eye: Vector3, direction: Vector3) -> void:
	camera.set_process(false)
	camera.arm.set_physics_process_internal(false)
	var mount := camera.cam.get_parent() as Node3D
	mount.global_transform = Transform3D(Basis.looking_at(direction, Vector3.UP), eye)
	camera.cam.transform = Transform3D.IDENTITY
	camera.cam.sight.global_transform = camera.cam.global_transform
