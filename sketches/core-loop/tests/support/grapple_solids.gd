extends RefCounted

const Augments := preload("res://src/movement/augments.gd")
const Picture := preload("res://tests/support/picture_body.gd")

# A hook may target empty space, but the ball must only collide with something it can see.
static func check(tree: SceneTree, ball: PhysicsBody3D, t, label: String) -> void:
	var seen := {}
	var missing := []
	for group in [Augments.ANCHOR_GROUP, Augments.WORLD_ANCHOR_GROUP]:
		for node in tree.get_nodes_in_group(group):
			var body := node as PhysicsBody3D
			if body == null or seen.has(body) or body.is_queued_for_deletion():
				continue
			seen[body] = true
			if not (body.collision_layer & ball.collision_mask or body.collision_mask & ball.collision_layer):
				continue
			for id in body.get_shape_owners():
				if body.is_shape_owner_disabled(id):
					continue
				var pose := body.global_transform * body.shape_owner_get_transform(id)
				for i in body.shape_owner_get_shape_count(id):
					var shape := body.shape_owner_get_shape(id, i)
					if not covered(body, pose, shape):
						missing.append(str(body.get_path()) + " " + shape.get_class())
	t.check(label + " solid grapple targets have matching visible geometry", missing.is_empty(), str(missing))


static func covered(body: PhysicsBody3D, pose: Transform3D, shape: Shape3D) -> bool:
	var box := shape.get_debug_mesh().get_aabb()
	var views := body.find_children("*", "MeshInstance3D", true, false)
	# A look may hide a body's own grey shape and draw it in a node of the same name beside it.
	if not views.any(func(view: MeshInstance3D) -> bool: return view.is_visible_in_tree()):
		for twin: Node in body.get_parent().find_children(String(body.name), "Node3D", true, false):
			if twin != body:
				views.append_array(twin.find_children("*", "MeshInstance3D", true, false))
	# A moving tip can share its visual with a larger landmark. Only count the local patch.
	if views.is_empty():
		views = body.get_parent().find_children("*", "MeshInstance3D", false, false)
	var patch := box.grow(box.get_longest_axis_size() * 0.25)
	var drawn := AABB()
	var found := false
	for view: MeshInstance3D in views:
		if not view.is_visible_in_tree() or view.layers == 0 or view.mesh == null or view.transparency >= 1.0:
			continue
		# A skinned mesh is drawn where its bones are, so its own box says nothing.
		if view.skin == null and not patch.intersects(pose.affine_inverse() * view.global_transform * view.get_aabb()):
			continue
		for p: Vector3 in pose.affine_inverse() * Picture.points(view):
			if patch.has_point(p):
				drawn = drawn.expand(p) if found else AABB(p, Vector3.ZERO)
				found = true
	# An animated enemy carries its hurtbox at the base of its rig. Require a
	# comparable span across its centre, and check both edges of fixed scenery.
	if not found or not drawn.has_point(box.get_center()):
		return false
	for axis in 3:
		if drawn.size[axis] < box.size[axis] * 0.85:
			return false
		if (body.collision_layer & Augments.WORLD_MASK) == 0:
			continue
		var margin := box.size[axis] * 0.15
		if drawn.position[axis] > box.position[axis] + margin or drawn.end[axis] < box.end[axis] - margin:
			return false
	return true
