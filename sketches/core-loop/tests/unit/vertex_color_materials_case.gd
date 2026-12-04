extends RefCounted

const Consumables := preload("res://src/build/consumables.gd")
const W50AssetHooks := preload("res://src/presentation/w50_asset_hooks.gd")


func run(t) -> void:
	var root := Node3D.new()
	var enamel := _glowing("ancient_enamel")
	var paint := _glowing("paint")
	var enamel_view := _view(root, enamel)
	var paint_view := _view(root, paint)

	var patched := Consumables.apply_vertex_color_materials(root)
	t.check("both named surfaces are patched", patched == 2, "%d patched" % patched)

	var enamel_copy := enamel_view.mesh.surface_get_material(0) as StandardMaterial3D
	t.check("ancient_enamel never glows once vertex colour is on",
		enamel_copy != null and enamel_copy != enamel and enamel_copy.vertex_color_use_as_albedo and not enamel_copy.emission_enabled,
		"%s: vertex colour %s, emission %s" % [enamel_copy, enamel_copy.vertex_color_use_as_albedo if enamel_copy else null, enamel_copy.emission_enabled if enamel_copy else null])

	var paint_copy := paint_view.mesh.surface_get_material(0) as StandardMaterial3D
	t.check("paint takes vertex colour and keeps its glow",
		paint_copy != null and paint_copy != paint and paint_copy.vertex_color_use_as_albedo and paint_copy.emission_enabled,
		"%s: vertex colour %s, emission %s" % [paint_copy, paint_copy.vertex_color_use_as_albedo if paint_copy else null, paint_copy.emission_enabled if paint_copy else null])

	t.check("the enamel material it was handed is left as it was",
		enamel.emission_enabled and not enamel.vertex_color_use_as_albedo,
		"emission %s, vertex colour %s" % [enamel.emission_enabled, enamel.vertex_color_use_as_albedo])

	root.free()

	var memo_path := Consumables.model_path_of(Consumables.FOREMAN_MEMO)
	var packed := ModelFile.kept(memo_path)
	var raw: Node = packed.instantiate() if packed != null else null
	var prop := W50AssetHooks.instantiate_prop(memo_path, "Memo", false)
	var imported := _enamel_of(raw)
	var routed := _enamel_of(prop)
	t.check("a w50 prop's ancient_enamel is the rule's own copy, with vertex colour and no glow",
		imported != null and routed != null and routed != imported and routed.vertex_color_use_as_albedo and not routed.emission_enabled,
		"%s: imported %s, prop %s" % [memo_path, imported, routed])
	if raw != null:
		raw.free()
	if prop != null:
		prop.free()


func _enamel_of(root: Node) -> StandardMaterial3D:
	if root == null:
		return null
	for view in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (view as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var mat := mesh.surface_get_material(s) as StandardMaterial3D
			if mat != null and mat.resource_name == "ancient_enamel":
				return mat
	return null


func _glowing(slot: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = slot
	mat.emission_enabled = true
	return mat


func _view(root: Node3D, mat: StandardMaterial3D) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)
	var view := MeshInstance3D.new()
	view.mesh = mesh
	root.add_child(view)
	return view
