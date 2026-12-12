extends RefCounted


static func reserve(mesh: MultiMesh, capacity: int) -> void:
	mesh.instance_count = capacity
	mesh.visible_instance_count = 0
	# Interpolated bounds include spare slots, even when the visible count is zero.
	for slot in capacity:
		mesh.set_instance_transform(slot, Transform3D.IDENTITY)
