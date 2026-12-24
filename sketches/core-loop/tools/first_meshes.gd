extends RefCounted

# Writes res://assets/generated/first_meshes.tres from the files a first start loads before it
# shows the pilots. Give it every scene file that loaded; only those with meshes count.

const OUT := "res://assets/generated/first_meshes.tres"
const FirstMeshes := preload("res://src/presentation/first_meshes.gd")
const Materials := preload("res://tools/code_materials.gd")

var file := FirstMeshes.new()
var _kinds := {}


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


func take(mesh: ArrayMesh) -> void:
	for i in mesh.get_surface_count():
		var paint := mesh.surface_get_material(i)
		if paint == null or mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		# Two that differ only in their pictures have the same shader.
		paint = Materials.bare(paint)
		var kind := "%s %x" % [Materials.kind_of(paint), mesh.surface_get_format(i)]
		if _kinds.has(kind):
			continue
		_kinds[kind] = true
		var one := _triangle(mesh, i)
		assert(one.surface_get_format(0) == mesh.surface_get_format(i))
		var surface := RenderingServer.mesh_get_surface(one.get_rid(), 0)
		surface.erase("material")
		file.materials.append(_paint(paint))
		file.surfaces.append(surface)


func save() -> void:
	print("FIRST_MESHES count=%d error=%d" % [file.materials.size(), ResourceSaver.save(file, OUT)])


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
