extends RefCounted

# The finish of park machines that world code stands up itself. A kit model names each surface after a set
# ("canal_timber", "sluice_iron"), and presentation hands over the function that turns such a name into a material.

static var _material_for := Callable()
static var _visual_builder := Callable()
static var _pending: Array[WeakRef] = []


static func reset_for_tests() -> void:
	_material_for = Callable()
	_visual_builder = Callable()
	_pending.clear()


# material_for(name: String) -> Material, or null for a name it does not know.
static func set_material_for(material_for: Callable) -> void:
	_material_for = material_for
	if not _material_for.is_valid() or _pending.is_empty():
		return
	var queued := _pending.duplicate()
	_pending.clear()
	for ref: WeakRef in queued:
		var node: Variant = ref.get_ref()
		if node is Node and is_instance_valid(node):
			dress(node as Node)


# visual_builder(row: Dictionary) -> Node3D, or null when no visual applies.
static func set_visual_builder(builder: Callable) -> void:
	_visual_builder = builder


static func build_visual(row: Dictionary) -> Node3D:
	return _visual_builder.call(row) if _visual_builder.is_valid() else null


static func named(surface: String) -> Material:
	return _material_for.call(surface) if _material_for.is_valid() else null


static func dress(root: Node) -> void:
	if not _material_for.is_valid():
		_pending.append(weakref(root))
		return
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for s in view.mesh.get_surface_count():
			var plain := view.mesh.surface_get_material(s)
			if plain != null:
				view.set_surface_override_material(s, named(plain.resource_name))


# One finish over all of it, in place of what its surfaces are named after.
static func finish(root: Node, surface: String) -> void:
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		view.material_override = named(surface)


# The same mesh with its finish on, for a MultiMesh, which has no material per surface of its own.
static func dressed(mesh: Mesh) -> Mesh:
	if mesh == null or not _material_for.is_valid():
		return mesh
	var made: Mesh = null
	for s in mesh.get_surface_count():
		var plain := mesh.surface_get_material(s)
		var finish := named(plain.resource_name) if plain != null else null
		if finish != null:
			if made == null:
				made = mesh.duplicate()
			made.surface_set_material(s, finish)
	return made if made != null else mesh
