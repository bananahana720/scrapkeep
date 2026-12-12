extends MultiMeshInstance3D

var _bodies: Array[Node3D] = []
var _poses: Array[Transform3D] = []


static func reserve(mesh: MultiMesh, capacity: int) -> void:
	mesh.instance_count = capacity
	mesh.visible_instance_count = 0
	# Interpolated bounds include spare slots, even when the visible count is zero.
	for slot in capacity:
		mesh.set_instance_transform(slot, Transform3D.IDENTITY)


func transform_for(body: Node3D) -> Transform3D:
	return body.global_transform


func refresh() -> void:
	for slot in _bodies.size():
		_poses[slot] = transform_for(_bodies[slot])
		multimesh.set_instance_transform(slot, _poses[slot])


func attach(body: Node3D) -> void:
	var slot := _bodies.size()
	if slot == multimesh.instance_count:
		reserve(multimesh, maxi(1, slot * 2))
		for i in slot:
			multimesh.set_instance_transform(i, _poses[i])
		multimesh.reset_instances_physics_interpolation()
	_bodies.append(body)
	_poses.append(transform_for(body))
	multimesh.set_instance_transform(slot, _poses[slot])
	multimesh.visible_instance_count = slot + 1
	multimesh.reset_instance_physics_interpolation(slot)
	if slot == 0:
		show()


func follow(body: Node3D) -> void:
	var slot := _bodies.find(body)
	if slot < 0:
		return
	_poses[slot] = transform_for(body)
	multimesh.set_instance_transform(slot, _poses[slot])


func detach(body: Node3D) -> void:
	var slot := _bodies.find(body)
	if slot < 0:
		return
	var last := _bodies.size() - 1
	if slot != last:
		_bodies[slot] = _bodies[last]
		_poses[slot] = _poses[last]
		multimesh.set_instance_transform(slot, _poses[slot])
		multimesh.reset_instance_physics_interpolation(slot)
	_bodies.pop_back()
	_poses.pop_back()
	multimesh.visible_instance_count = last
	if last == 0:
		hide()


func pose(index: int) -> Transform3D:
	return _poses[index]
