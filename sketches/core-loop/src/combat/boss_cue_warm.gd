extends RefCounted

# Submit the exact mesh format and material at entry. The first strike must not
# block on a new rendering pipeline. Keep the sample beyond the far plane.
static func submit(host: Node, view: GeometryInstance3D) -> void:
	if not host.is_inside_tree():
		view.free()
		return
	view.name = "WarmBossCue"
	view.process_mode = Node.PROCESS_MODE_DISABLED
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position.y = -10000.0
	view.extra_cull_margin = 16384.0
	host.add_child(view)
	var tree := host.get_tree()
	for i in 3:
		await tree.process_frame
	if is_instance_valid(view):
		view.queue_free()
