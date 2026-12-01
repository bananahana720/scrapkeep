extends RefCounted

const Palette := preload("res://src/core/palette.gd")

const DEVICE_SLOTS := ["device_concrete", "device_metal", "device_marks"]
const CAGE_SLOTS := ["cage_steel", "cage_signal"]
const SLOTS := {
	"device_concrete": {"roughness": 0.95, "metallic": 0.0},
	"device_metal": {"roughness": 0.68, "metallic": 0.28},
	"device_marks": {"roughness": 0.85, "metallic": 0.0},
	"cage_steel": {"roughness": 0.72, "metallic": 0.25},
	"cage_signal": {"roughness": 0.72, "metallic": 0.25},
}
const ROUGH := {"device_metal": 0.68, "device_marks": 0.85}
const LOD_M := [60.0, 150.0]

static var _kits: Dictionary = {}
static var _device_kits: Dictionary = {}
static var _packed: Dictionary = {}
static var _warned: Dictionary = {}
static var _flat: StandardMaterial3D


static func reset_for_tests() -> void:
	_kits.clear()
	_device_kits.clear()
	_packed.clear()
	_warned.clear()
	_flat = null


static func has_warned(path: String) -> bool:
	return _warned.has(path)


static func set_device_parts(path: String, entries: Array) -> void:
	_device_kits[path] = entries


static func packed_scene(path: String, warn_message := "") -> PackedScene:
	var packed: PackedScene = _packed.get(path)
	if packed == null and ResourceLoader.exists(path):
		packed = load(path) as PackedScene
		if packed != null:
			_packed[path] = packed
	if packed == null and warn_message != "" and not _warned.has(path):
		_warned[path] = true
		push_warning(warn_message)
	return packed


static func slot_material(slot: String) -> StandardMaterial3D:
	if not SLOTS.has(slot):
		return null
	var row: Dictionary = SLOTS[slot]
	var mat := Palette.solid(Color.WHITE)
	mat.resource_name = slot
	mat.vertex_color_use_as_albedo = true
	mat.roughness = float(row["roughness"])
	mat.metallic = float(row["metallic"])
	return mat


static func vertex_span(vertices: PackedVector3Array) -> Vector3:
	var reach := Vector3.ZERO
	for at in vertices:
		reach = reach.max(at.abs())
	return reach * 2.0


static func device_parts(path: String, required: Array, allowed_slots: Array = DEVICE_SLOTS, dress: Callable = Callable(), max_surfaces := 0) -> Array:
	if _device_kits.has(path):
		return _device_kits[path]
	var entries: Array = []
	var packed: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed != null:
		var scene := packed.instantiate()
		if scene == null:
			_device_kits[path] = entries
			if not _warned.has(path):
				_warned[path] = true
				push_warning("model_kit: %s cannot instantiate; keeping greybox" % path)
			return entries
		var valid := scene is Node3D
		var found := {}
		for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			if view.mesh == null or view.mesh.get_surface_count() == 0 or (max_surfaces > 0 and view.mesh.get_surface_count() != max_surfaces):
				valid = false
				break
			var mesh := view.mesh.duplicate() as Mesh
			for s in mesh.get_surface_count():
				var source := mesh.surface_get_material(s)
				var slot := String(source.resource_name) if source != null else ""
				var mat := slot_material(slot) if allowed_slots.has(slot) else null
				var arrays := mesh.surface_get_arrays(s)
				if (mat == null or arrays.size() != Mesh.ARRAY_MAX
					or arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_VERTEX].is_empty()
					or arrays[Mesh.ARRAY_COLOR] == null or arrays[Mesh.ARRAY_COLOR].size() != arrays[Mesh.ARRAY_VERTEX].size()):
					valid = false
					break
				var finished: Material = dress.call(mat, arrays) if dress.is_valid() else mat
				mesh.surface_set_material(s, finished)
			if not valid:
				break
			var xf := Transform3D.IDENTITY
			var walk: Node = view
			while walk != scene and walk != null:
				if walk is Node3D:
					xf = (walk as Node3D).transform * xf
				walk = walk.get_parent()
			found[String(view.name)] = true
			entries.append({"name": String(view.name), "mesh": mesh, "xform": xf})
		valid = valid and found.size() == required.size() and entries.size() == required.size()
		for req in required:
			valid = valid and found.has(req)
		scene.free()
		if not valid:
			entries.clear()
	_device_kits[path] = entries
	if entries.is_empty() and not _warned.has(path):
		_warned[path] = true
		push_warning("model_kit: %s missing or malformed; keeping greybox" % path)
	return entries


static func attach(entries: Array, part_name: String, parent: Node3D) -> MeshInstance3D:
	for entry in entries:
		if entry.name == part_name:
			var view := MeshInstance3D.new()
			view.name = entry.name
			view.mesh = entry.mesh
			view.transform = entry.xform
			parent.add_child(view)
			return view
	return null


static func part(path: String, required: Array, part_name: String, parent: Node3D) -> MeshInstance3D:
	var mesh: Mesh = _meshes(path, required).get(part_name)
	if mesh == null:
		return null
	var view := MeshInstance3D.new()
	view.name = part_name
	view.mesh = mesh
	parent.add_child(view)
	return view


static func whole(path: String, parent: Node3D) -> MeshInstance3D:
	var first: MeshInstance3D = null
	var stems := [path, path.replace(".glb", "_lod1.glb"), path.replace(".glb", "_lod2.glb")]
	var have := stems.filter(func(stem: String) -> bool: return (stem == path or ResourceLoader.exists(stem)) and not _meshes(stem, []).is_empty())
	if have.is_empty() or have[0] != path:
		return null
	if _flat == null:
		_flat = StandardMaterial3D.new()
		_flat.vertex_color_use_as_albedo = true
		_flat.vertex_color_is_srgb = false
		_flat.roughness = 0.8
	for i in have.size():
		var view := MeshInstance3D.new()
		view.mesh = _meshes(have[i], []).values()[0]
		view.material_override = _flat
		if i > 0:
			view.visibility_range_begin = LOD_M[i - 1]
		if i < have.size() - 1:
			view.visibility_range_end = LOD_M[i]
		if first == null:
			first = view
			parent.add_child(view)
		else:
			first.add_child(view)
	return first


static func _meshes(path: String, required: Array) -> Dictionary:
	if _kits.has(path):
		return _kits[path]
	var meshes := {}
	_kits[path] = meshes
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null:
		push_warning("model_kit: %s missing; its parts stay plain shapes" % path)
		return meshes
	var scene := packed.instantiate()
	for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or view.mesh.get_surface_count() == 0:
			continue
		var mesh := view.mesh.duplicate() as Mesh
		for s in mesh.get_surface_count():
			var source := mesh.surface_get_material(s)
			var slot := String(source.resource_name) if source != null else ""
			var mat := StandardMaterial3D.new()
			mat.resource_name = slot
			mat.vertex_color_use_as_albedo = true
			mat.roughness = ROUGH.get(slot, 0.8)
			mat.metallic = 0.28 if slot == "device_metal" else 0.0
			mesh.surface_set_material(s, mat)
		meshes[String(view.name)] = mesh
	scene.free()
	for name in required:
		if not meshes.has(name):
			push_warning("model_kit: %s lacks %s; its parts stay plain shapes" % [path, name])
			meshes.clear()
			break
	return meshes
