extends RefCounted

# The drawn mesh of a body as solids on a layer nobody else uses, one per bone or mesh node, so a test can ask how far
# a ball is from what the player sees. Call `follow()` each tick before `near()`.
const LAYER := 1 << 20

var _parts: Array[Dictionary] = []
var _root: Node3D
var _query := PhysicsShapeQueryParameters3D.new()
var _ball := SphereShape3D.new()


func _init(owner: Node3D, home: Node3D) -> void:
	_root = Node3D.new()
	home.add_child(_root)
	_query.shape = _ball
	_query.collision_mask = LAYER
	for view in owner.find_children("*", "MeshInstance3D", true, false):
		var mesh := view as MeshInstance3D
		if mesh.mesh == null or mesh.layers == 0 or not mesh.is_visible_in_tree():
			continue
		var skeleton := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
		if mesh.skin == null or skeleton == null:
			_add(mesh.mesh.get_faces(), mesh, null, -1)
			continue
		for bone_faces in _by_bone(mesh, skeleton):
			_add(bone_faces[1], mesh, skeleton, bone_faces[0])
	follow()


func size() -> int:
	return _parts.size()


func free_all() -> void:
	_root.queue_free()


func follow() -> void:
	for part in _parts:
		if not is_instance_valid(part.mesh):
			continue
		var at: Transform3D = part.mesh.global_transform
		if part.skeleton != null:
			at = part.skeleton.global_transform * part.skeleton.get_bone_global_pose(part.bone)
		# A piece that is gone is drawn folded up to a point: nobody sees it, and the physics takes no such transform.
		var drawn := at.basis.determinant() != 0.0
		part.body.collision_layer = LAYER if drawn else 0
		if drawn:
			PhysicsServer3D.body_set_state(part.body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, at)


func near(at: Vector3, radius: float) -> bool:
	_ball.radius = radius
	_query.transform = Transform3D(Basis.IDENTITY, at)
	return not _root.get_world_3d().direct_space_state.intersect_shape(_query, 1).is_empty()


# Every drawn point of a mesh in the world, a skinned one in the pose its bones have now.
static func points(view: MeshInstance3D) -> PackedVector3Array:
	var skeleton := view.get_node_or_null(view.skeleton) as Skeleton3D
	if view.skin == null or skeleton == null:
		return view.global_transform * view.mesh.get_faces()
	var out := PackedVector3Array()
	for bone_faces in _by_bone(view, skeleton):
		out.append_array(skeleton.global_transform * skeleton.get_bone_global_pose(bone_faces[0]) * bone_faces[1])
	return out


func _add(faces: PackedVector3Array, mesh: MeshInstance3D, skeleton: Skeleton3D, bone: int) -> void:
	if faces.is_empty():
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	body.add_child(holder)
	_root.add_child(body)
	_parts.append({"body": body, "mesh": mesh, "skeleton": skeleton, "bone": bone})


static func _by_bone(view: MeshInstance3D, skeleton: Skeleton3D) -> Array:
	var out := {}
	var skin := view.skin
	for s in view.mesh.get_surface_count():
		var arrays := view.mesh.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		var index = arrays[Mesh.ARRAY_INDEX]
		var each: int = bones.size() / points.size()
		for i in range(0, index.size(), 3):
			var first: int = index[i] * each
			var best := first
			for k in range(first, first + each):
				if weights[k] > weights[best]:
					best = k
			var bind: int = bones[best]
			if not out.has(bind):
				out[bind] = PackedVector3Array()
			for k in 3:
				out[bind].append(skin.get_bind_pose(bind) * points[index[i + k]])
	return out.keys().map(func(bind: int): return [skin.get_bind_bone(bind) if skin.get_bind_bone(bind) >= 0
		else skeleton.find_bone(skin.get_bind_name(bind)), out[bind]])
