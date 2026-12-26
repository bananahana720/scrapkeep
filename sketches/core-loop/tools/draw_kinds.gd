extends RefCounted

# What the driver has to compile for a view: the code of each material on it, and the vertex layout it is drawn with.
# Two views of one kind share their compiled work, so the second one never holds the picture.
# The names are only for comparing. A material that switches a feature on becomes another kind.


static func of_tree(root: Node) -> Dictionary:
	var out := {}
	for view: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		for kind in of(view):
			out[kind] = view
	if root is GeometryInstance3D:
		for kind in of(root):
			out[kind] = root
	return out


static func of(view: GeometryInstance3D) -> PackedStringArray:
	var out := PackedStringArray()
	if view is MultiMeshInstance3D and view.multimesh != null:
		_add(out, view, view.multimesh.mesh, "many%d%d" % [int(view.multimesh.use_colors), int(view.multimesh.use_custom_data)])
	elif view is GPUParticles3D:
		for i in view.draw_passes:
			_add(out, view, view.get_draw_pass_mesh(i), "particles")
	elif view is CPUParticles3D:
		_add(out, view, view.mesh, "particles")
	elif view is MeshInstance3D:
		_add(out, view, view.mesh, "skinned" if view.skin != null else "one")
	return out


static func _add(out: PackedStringArray, view: GeometryInstance3D, mesh: Mesh, how: String) -> void:
	if mesh == null:
		return
	for i in mesh.get_surface_count():
		var layout := "%s %s" % [how, _layout(mesh, i)]
		var paint: Material = view.material_override
		if paint == null and view is MeshInstance3D:
			paint = view.get_surface_override_material(i)
		if paint == null:
			paint = mesh.surface_get_material(i)
		while paint != null:
			out.append("%s | %s" % [layout, code_of(paint)])
			paint = paint.next_pass
		if view.material_overlay != null:
			out.append("%s | %s" % [layout, code_of(view.material_overlay)])


# Asked of the server: only there does a mesh that is built by hand say whether it is made of lines or triangles.
static func _layout(mesh: Mesh, surface: int) -> String:
	var row := RenderingServer.mesh_get_surface(mesh.get_rid(), surface)
	return "%d/%d" % [row.primitive, row.format]


static func code_of(paint: Material) -> String:
	if paint is ShaderMaterial:
		if paint.shader == null:
			return "no shader"
		# Two shaders of the same words are two to the driver.
		return paint.shader.resource_path if paint.shader.resource_path != "" else "code %d of %d" % [paint.shader.code.hash(), paint.shader.get_instance_id()]
	var on := PackedStringArray()
	for row in paint.get_property_list():
		if not row.usage & PROPERTY_USAGE_STORAGE or row.name in ["render_priority", "script"] or String(row.name).begins_with("metadata/"):
			continue
		if row.type in [TYPE_BOOL, TYPE_INT] and int(paint.get(row.name)) != 0:
			on.append("%s=%d" % [row.name, int(paint.get(row.name))])
		elif row.type == TYPE_OBJECT and String(row.name).ends_with("_texture") and paint.get(row.name) != null:
			on.append(row.name)
	return "%s %s" % [paint.get_class(), " ".join(on)]
