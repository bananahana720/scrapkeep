@warning_ignore_start("return_value_discarded")
extends SceneTree

# Makes the shape that casts the shadow of each crew machine, beside its model. Run it again when a machine's model changes:
#   godot --headless --path sketches/core-loop --script res://tools/machine_shadow_bake.gd

const MachineBody := preload("res://src/presentation/machine_body.gd")
# Points nearer to each other than this, on the same bone, become one.
const JOIN_M := 0.0005
const SPLIT_DEG := 60.0


func _initialize() -> void:
	for kind: String in MachineBody.BUILT:
		var scene := (load(MachineBody.DIR + kind + ".glb") as PackedScene).instantiate()
		var mesh := welded((scene.find_child("Machine*", true, false) as MeshInstance3D).mesh)
		scene.free()
		var failed := ResourceSaver.save(mesh, MachineBody.DIR + kind + MachineBody.SHADOW, ResourceSaver.FLAG_COMPRESS)
		print(kind, ": ", "%d triangles" % roundi(mesh.surface_get_array_index_len(0) / 3.0) if failed == OK else error_string(failed))
	quit()


# The same outline as only a shadow can use it: points, bones and steps of detail, no normals, paint or glass.
static func welded(whole: Mesh) -> ArrayMesh:
	var was := whole.surface_get_arrays(0)
	var points: PackedVector3Array = was[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = was[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = was[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bones.size() / points.size()
	var seen := {}
	var into := PackedInt32Array()
	var new_points := PackedVector3Array()
	var new_bones := PackedInt32Array()
	var new_weights := PackedFloat32Array()
	for i in points.size():
		var key := [points[i].snappedf(JOIN_M), bones[i * per]]
		if not seen.has(key):
			seen[key] = new_points.size()
			new_points.append(points[i])
			new_bones.append_array(bones.slice(i * per, i * per + per))
			new_weights.append_array(weights.slice(i * per, i * per + per))
		into.append(seen[key])
	var new_index := PackedInt32Array()
	var index: PackedInt32Array = was[Mesh.ARRAY_INDEX]
	for j in range(0, index.size(), 3):
		var a := into[index[j]]
		var b := into[index[j + 1]]
		var c := into[index[j + 2]]
		if a != b and b != c and a != c:
			new_index.append_array([a, b, c])
	var made := []
	made.resize(Mesh.ARRAY_MAX)
	made[Mesh.ARRAY_VERTEX] = new_points
	made[Mesh.ARRAY_BONES] = new_bones
	made[Mesh.ARRAY_WEIGHTS] = new_weights
	made[Mesh.ARRAY_INDEX] = new_index
	var steps := ImporterMesh.new()
	steps.add_surface(Mesh.PRIMITIVE_TRIANGLES, made)
	steps.generate_lods(SPLIT_DEG, 0.0, [])
	return steps.get_mesh()
