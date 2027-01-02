extends RefCounted

# Writes res://assets/generated/first_meshes.tres from the files a first start loads before it
# shows the pilots. Give it every scene file that loaded; only those with meshes count.

const OUT := "res://assets/generated/first_meshes.tres"
const FirstMeshes := preload("res://src/presentation/first_meshes.gd")
const Materials := preload("res://tools/code_materials.gd")

var file := FirstMeshes.new()
var _kinds := {}
# Mesh, surface and material that were looked at. To ask a material for its kind takes long.
var _seen := {}


func kinds() -> Dictionary:
	return _kinds


func take_files(paths: PackedStringArray) -> void:
	for path in paths:
		var scene := load(path) as PackedScene
		if scene == null:
			continue
		var state := scene.get_state()
		for node in state.get_node_count():
			for at in state.get_node_property_count(node):
				var value: Variant = state.get_node_property_value(node, at)
				if value is ArrayMesh:
					take(value)


# Every mesh that stands under `top`, with the material it wears there.
func take_views(top: Node) -> void:
	for view: GeometryInstance3D in top.find_children("*", "GeometryInstance3D", true, false):
		take_view(view)


func take_view(view: GeometryInstance3D) -> void:
	var drawn: Array[Mesh] = []
	var single := view as MeshInstance3D
	var many := view as MultiMeshInstance3D
	var cloud := view as GPUParticles3D
	var puffs := view as CPUParticles3D
	if single != null:
		drawn.append(single.mesh)
	elif many != null and many.multimesh != null:
		drawn.append(many.multimesh.mesh)
	elif cloud != null:
		for i in cloud.draw_passes:
			drawn.append(cloud.get_draw_pass_mesh(i))
	elif puffs != null:
		drawn.append(puffs.mesh)
	for mesh in drawn:
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var paint: Material = view.material_override
			if paint == null and single != null:
				paint = single.get_active_material(i)
			elif paint == null:
				paint = mesh.surface_get_material(i)
			for worn: Material in [paint, view.material_overlay]:
				while worn != null:
					_take(mesh, i, worn)
					worn = worn.next_pass


# A material whose switches changed since it was seen is looked at again.
func look_again() -> void:
	_seen.clear()


# These are left out.
func skip(others: Dictionary) -> void:
	_kinds.merge(others)


# False when it was known already.
func know(paint: Material, format: int) -> bool:
	var kind := "%s %x" % [Materials.kind_of(paint), format]
	var is_new := not _kinds.has(kind)
	_kinds[kind] = true
	return is_new


func take(mesh: ArrayMesh) -> void:
	for i in mesh.get_surface_count():
		_take(mesh, i, mesh.surface_get_material(i))


func _take(any: Mesh, i: int, paint: Material) -> void:
	if paint == null or any is PointMesh or (any is ArrayMesh and (any as ArrayMesh).surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES):
		return
	var pair := "%d %d %d" % [any.get_instance_id(), i, paint.get_instance_id()]
	if _seen.has(pair):
		return
	_seen[pair] = true
	# Two that differ only in their pictures have the same shader.
	paint = Materials.bare(paint)
	# The engine lays out the shapes of its own itself.
	var mesh := any as ArrayMesh
	if mesh == null:
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, any.surface_get_arrays(i))
		i = 0
	if not know(paint, mesh.surface_get_format(i)):
		return
	var one := _triangle(mesh, i)
	assert(one.surface_get_format(0) == mesh.surface_get_format(i))
	var surface := RenderingServer.mesh_get_surface(one.get_rid(), 0)
	surface.erase("material")
	file.materials.append(_paint(paint))
	file.surfaces.append(surface)


func save(to := OUT) -> void:
	print("FIRST_MESHES count=%d error=%d %s" % [file.materials.size(), ResourceSaver.save(file, to), to])


# Several layouts share one material.
func _paint(paint: Material) -> Material:
	for known in file.materials:
		if Materials.kind_of(known) == Materials.kind_of(paint):
			return known
	return paint


static func _triangle(mesh: ArrayMesh, at: int) -> ArrayMesh:
	var arrays := mesh.surface_get_arrays(at)
	var points: int = arrays[Mesh.ARRAY_VERTEX].size()
	for i in arrays.size():
		if arrays[i] != null and i != Mesh.ARRAY_INDEX:
			@warning_ignore("integer_division")
			arrays[i] = arrays[i].slice(0, arrays[i].size() / points * 3)
	if arrays[Mesh.ARRAY_INDEX] != null:
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var one := ArrayMesh.new()
	one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mesh.surface_get_format(at))
	return one
