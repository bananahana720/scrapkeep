extends MeshInstance3D
# A wall on its way down, in lumps: one skin and so one draw, with a bone in the middle of each lump. Every bone goes where its
# holder is, and whoever breaks the wall hangs the holders on what falls. It goes when the last of them has gone.

# The bones of the lumps begin so. Any other bone is what stands behind them, and that is gone at once.
const LUMP := "Bit"
const GONE := 0.0001


# A model of such a wall, read once: the lumps by bone, and the middle and the size of each.
class Lumps:
	var mesh: Mesh
	var skin: Skin
	var bones: Array[StringName] = []
	var middles: Array[Vector3] = []
	var boxes: Array[AABB] = []
	var behind: Array[StringName] = []

	func read(kit: PackedScene) -> void:
		var scene := kit.instantiate()
		var view: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
		mesh = view.mesh
		skin = view.skin
		var arrays := mesh.surface_get_arrays(0)
		var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var holds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		@warning_ignore("integer_division")
		var each := holds.size() / spots.size()
		var all: Dictionary[int, AABB] = {}
		for i in spots.size():
			var bind := holds[i * each]
			all[bind] = all[bind].expand(spots[i]) if all.has(bind) else AABB(spots[i], Vector3.ZERO)
		for bind in skin.get_bind_count():
			if not String(skin.get_bind_name(bind)).begins_with(LUMP):
				behind.append(skin.get_bind_name(bind))
				continue
			var middle := skin.get_bind_pose(bind).affine_inverse().origin
			bones.append(skin.get_bind_name(bind))
			middles.append(middle)
			boxes.append(AABB(all[bind].position - middle, all[bind].size))
		scene.free()


# One for each lump.
var holders: Array[Node3D] = []
var _bones := Skeleton3D.new()


func stand(lumps: Lumps, look: Material, frame: Transform3D) -> void:
	top_level = true
	global_transform = frame
	mesh = lumps.mesh
	material_override = look
	add_child(_bones)
	for i in lumps.bones.size():
		var bone := _bones.add_bone(lumps.bones[i])
		_bones.set_bone_pose(bone, Transform3D(Basis.IDENTITY, lumps.middles[i]))
		holders.append(Node3D.new())
	for bone_name in lumps.behind:
		_bones.set_bone_pose(_bones.add_bone(bone_name), Transform3D(Basis.from_scale(Vector3.ONE * GONE), Vector3.ZERO))
	skin = lumps.skin
	skeleton = get_path_to(_bones)


func _process(_delta: float) -> void:
	var into := global_transform.affine_inverse()
	# What falls moves in ticks and is drawn between them, and so is the bone.
	var left := 0
	for i in holders.size():
		var there := is_instance_valid(holders[i])
		if there:
			_bones.set_bone_pose(i, into * holders[i].get_global_transform_interpolated())
			left += 1
		elif _bones.get_bone_pose_scale(i).x > GONE * 2.0:
			_bones.set_bone_pose_scale(i, Vector3.ONE * GONE)
	if left == 0:
		queue_free()
