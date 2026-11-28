class_name EnemyCasting
extends RefCounted

const PaletteMaterials := preload("res://src/presentation/palette_materials.gd")


static func parts(authored: String, tag: String, bake_parents := false) -> Array:
	return ModelFile.held(ModelVariants.path(authored), tag, func(root: Node) -> Array: return _cast(root, tag, bake_parents), [])


static func _cast(root: Node, tag: String, bake_parents: bool) -> Array:
	var out: Array = []
	var painted := PaletteMaterials.solid(Color.WHITE)
	painted.vertex_color_use_as_albedo = true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var mesh: Mesh = mi.mesh.duplicate()
		var flash := -1
		for i in mesh.get_surface_count():
			if ModelFile.slot(mesh.surface_get_material(i), tag) == "fleet_paint":
				flash = i
			mesh.surface_set_material(i, painted)
		out.append({"name": mi.name, "mesh": mesh, "xform": ModelFile.relative(mi, root) if bake_parents else mi.transform, "flash": flash})
	return out
