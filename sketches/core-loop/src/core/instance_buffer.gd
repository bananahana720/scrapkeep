extends MultiMeshInstance3D

var _bodies: Array[Node3D] = []
var _slots: Dictionary[Node3D, int] = {}
var _poses: Array[Transform3D] = []


static func reserve(mesh: MultiMesh, capacity: int) -> void:
	mesh.instance_count = capacity
	mesh.visible_instance_count = 0
	# Interpolated bounds include spare slots, even when the visible count is zero.
	for slot in capacity:
		mesh.set_instance_transform(slot, Transform3D.IDENTITY)


func transform_for(body: Node3D) -> Transform3D:
	return body.global_transform


func color_for(_body: Node3D) -> Color:
	return Color.WHITE


func refresh_color(slot: int) -> void:
	if multimesh.use_colors:
		multimesh.set_instance_color(slot, color_for(_bodies[slot]))


func refresh() -> void:
	for slot in _bodies.size():
		_poses[slot] = transform_for(_bodies[slot])
		multimesh.set_instance_transform(slot, _poses[slot])


func attach(body: Node3D) -> void:
	if _slots.has(body):
		follow(body)
		return
	var slot := _bodies.size()
	if slot == multimesh.instance_count:
		reserve(multimesh, maxi(1, slot * 2))
		for i in slot:
			multimesh.set_instance_transform(i, _poses[i])
			refresh_color(i)
		multimesh.reset_instances_physics_interpolation()
	_slots[body] = slot
	if "proxy_slot" in body:
		body.proxy_slot = slot
	_bodies.append(body)
	_poses.append(transform_for(body))
	refresh_color(slot)
	multimesh.set_instance_transform(slot, _poses[slot])
	multimesh.visible_instance_count = slot + 1
	multimesh.reset_instance_physics_interpolation(slot)
	if slot == 0:
		show()


func follow(body: Node3D) -> void:
	var slot: int = _slots.get(body, -1)
	if slot < 0:
		return
	var xf := transform_for(body)
	_poses[slot] = xf
	multimesh.set_instance_transform(slot, xf)


func follow_slot(slot: int, xf: Transform3D) -> void:
	_poses[slot] = xf
	multimesh.set_instance_transform(slot, xf)


func _place(slot: int, body: Node3D, xf: Transform3D) -> void:
	_bodies[slot] = body
	_slots[body] = slot
	if "proxy_slot" in body:
		body.proxy_slot = slot
	follow_slot(slot, xf)
	refresh_color(slot)
	multimesh.reset_instance_physics_interpolation(slot)


# One MultiMesh draw submits its entire visible prefix, even if only one hull
# is on screen. Keep hidden slots live so a camera turn needs no new bodies.
func fit_view(planes: Array[Plane]) -> void:
	var shown := multimesh.visible_instance_count
	var end := _poses.size()
	if not planes.is_empty() and end > 0:
		var hull := multimesh.mesh.get_aabb()
		var slot := 0
		while slot < end:
			if not _in_view(planes, _poses[slot] * hull, slot < shown):
				end -= 1
				while slot < end and not _in_view(planes, _poses[end] * hull, end < shown):
					end -= 1
				if slot == end:
					break
				var outgoing := _bodies[slot]
				var pose_out := _poses[slot]
				_place(slot, _bodies[end], _poses[end])
				_place(end, outgoing, pose_out)
			slot += 1
	if end != shown:
		multimesh.visible_instance_count = end


static func _in_view(planes: Array[Plane], box: AABB, shown: bool) -> bool:
	var centre := box.get_center()
	# Allow motion between physics poses. Release a departing hull later than
	# an incoming one so the two never trade slots on every edge crossing.
	var reach := box.size.length() * 0.5 + (2.5 if shown else 1.5)
	for plane in planes:
		if plane.distance_to(centre) > reach:
			return false
	return true


func detach(body: Node3D) -> void:
	var slot: int = _slots.get(body, -1)
	if slot < 0:
		return
	_slots.erase(body)
	if "proxy_slot" in body:
		body.proxy_slot = -1
	var last := _bodies.size() - 1
	if slot != last:
		_place(slot, _bodies[last], _poses[last])
	_bodies.pop_back()
	_poses.pop_back()
	multimesh.visible_instance_count = last
	if last == 0:
		hide()


func pose(index: int) -> Transform3D:
	return _poses[index]
