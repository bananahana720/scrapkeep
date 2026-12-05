extends SceneTree

const T := preload("res://tests/support/t.gd")
const DIRECTORY := "res://assets/models/highdraft/"
const SPEC := {
	"sky_cloud": {"cap": [1000, 1000, 2], "slot": "glass", "size": Vector3(80, 12, 40), "bottom": -6.0,
		"parts": ["CloudHull"], "sockets": {"join_l": Vector3(-40, 0, 0), "join_r": Vector3(40, 0, 0)}},
	"sky_mesa": {"cap": [1000, 1000, 2], "slot": "M1_stone", "size": Vector3(60, 50, 40), "bottom": 0.0,
		"parts": ["MesaHull"], "sockets": {"crown": Vector3(0, 50, 0)}},
	"sky_cradle": {"cap": [500, 320, 1], "slot": "paint", "size": Vector3(30, 8, 22), "bottom": -8.0,
		"parts": ["CradleHull", "Deck", "Keel", "Rib_l", "Rib_r"],
		"sockets": {"hang_l": Vector3(-10, -2, 0), "hang_r": Vector3(10, -2, 0)}},
	"sky_loom": {"cap": [500, 320, 1], "slot": "paint", "size": Vector3(50, 60, 20), "bottom": 0.0,
		"parts": ["LoomHull", "Beam_l", "Beam_r", "Beam_back", "Weight"],
		"sockets": {"weight_hang": Vector3(0, 45, 0)}},
	"sky_blades": {"cap": [500, 320, 1], "slot": "ancient_enamel", "size": Vector3(24, 80, 3), "bottom": 0.0,
		"parts": ["BladeHull", "Blade_l", "Blade_r"],
		"sockets": {"blade_l": Vector3(-8, 0, 0), "blade_r": Vector3(8, 0, 0)}},
}
var _t := T.new("dress_mhs_assets_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var override := OS.get_environment("SCRAPKEEP_MHS_ASSET_DIR")
	for name: String in SPEC:
		var path := ProjectSettings.globalize_path(DIRECTORY + name + ".glb") if override.is_empty() else override.path_join(name + ".glb")
		_t.check("%s GLB exists" % name, FileAccess.file_exists(path))
		if not FileAccess.file_exists(path):
			continue
		var state := GLTFState.new()
		var document := GLTFDocument.new()
		var err := document.append_from_file(path, state)
		_t.check("%s GLB parses" % name, err == OK)
		if err != OK:
			continue
		_raw(name, state.json)
		var scene := document.generate_scene(state) as Node3D
		_t.check("%s Godot scene generates" % name, scene != null)
		if scene == null:
			continue
		root.add_child(scene)
		_scene(name, scene)
		scene.free()
		if override.is_empty():
			var packed := load(DIRECTORY + name + ".glb") as PackedScene
			_t.check("%s imported PackedScene loads" % name, packed != null)
			if packed != null:
				var imported := packed.instantiate() as Node3D
				root.add_child(imported)
				_scene(name, imported)
				imported.free()
	quit(_t.verdict())


func _raw(name: String, doc: Dictionary) -> void:
	var spec: Dictionary = SPEC[name]
	var nodes: Array = doc.get("nodes", [])
	var meshes: Array = doc.get("meshes", [])
	var accessors: Array = doc.get("accessors", [])
	var materials: Array = doc.get("materials", [])
	var triangles := 0
	var vertices := 0
	var draws := 0
	var names := {}
	var referenced_meshes := {}
	for node: Dictionary in nodes:
		var label: String = node.get("name", "")
		_t.check("%s unique node %s" % [name, label], not names.has(label))
		names[label] = true
		_t.check("%s %s is static" % [name, label], not node.has("skin"))
		if not node.has("mesh"):
			continue
		referenced_meshes[int(node.mesh)] = true
		for primitive: Dictionary in meshes[node.mesh].primitives:
			draws += 1
			_t.check("%s indexed triangles" % name, int(primitive.get("mode", 4)) == 4 and primitive.has("indices"))
			var position: Dictionary = accessors[primitive.attributes.POSITION]
			vertices += int(position.count)
			if primitive.has("indices"):
				var count := int(accessors[primitive.indices].count)
				_t.check("%s complete triangles" % name, count % 3 == 0)
				triangles += count / 3
			_t.check("%s assigned material" % name, primitive.has("material") and int(primitive.get("material", -1)) < materials.size())
	var cap: Array = spec.cap
	_t.check("%s triangles %d <= %d" % [name, triangles, cap[0]], triangles > 0 and triangles <= cap[0])
	_t.check("%s vertices %d <= %d" % [name, vertices, cap[1]], vertices > 0 and vertices <= cap[1])
	_t.check("%s draws %d <= %d" % [name, draws, cap[2]], draws > 0 and draws <= cap[2])
	_t.check("%s exactly one material family" % name, materials.size() == 1)
	_t.check("%s no uncounted mesh variants" % name, referenced_meshes.size() == meshes.size())
	for material: Dictionary in materials:
		_t.check("%s slot %s" % [name, material.get("name", "")], material.get("name", "") == spec.slot)
		var emission: Array = material.get("emissiveFactor", [0, 0, 0])
		_t.check("%s no emitted cue" % name, emission == [0, 0, 0] and not material.get("extensions", {}).has("KHR_materials_emissive_strength"))
		if name == "sky_cloud":
			var factor: Array = material.get("pbrMetallicRoughness", {}).get("baseColorFactor", [1, 1, 1, 1])
			_t.check("%s translucent M5-derived shell" % name, material.get("alphaMode", "OPAQUE") == "BLEND" and factor[3] > 0 and factor[3] < 1)
	_t.check("%s no new surface atlas" % name, doc.get("textures", []).is_empty() and doc.get("images", []).is_empty())
	_t.check("%s static rest pose" % name, doc.get("animations", []).is_empty() and doc.get("skins", []).is_empty())
	_t.check("%s no reward/hazard light" % name, not doc.get("extensions", {}).has("KHR_lights_punctual"))
	for part: String in spec.parts:
		_t.check("%s named part %s" % [name, part], names.has(part))
	for label: String in spec.sockets:
		_t.check("%s named socket %s" % [name, label], names.has(label))
	_t.check("%s named root" % name, names.has(name))
	var expected_names := {name: true}
	for part: String in spec.parts:
		expected_names[part] = true
	for label: String in spec.sockets:
		expected_names[label] = true
	_t.check("%s only contracted nodes; no extra hard points" % name, names.size() == expected_names.size())
	print("MHS_RAW %s triangles=%d vertices=%d materials=%d draws=%d" % [name, triangles, vertices, materials.size(), draws])


func _scene(name: String, scene: Node3D) -> void:
	var spec: Dictionary = SPEC[name]
	var asset_root := scene.find_child(name, true, false) as Node3D
	_t.check("%s root survives import" % name, asset_root != null)
	if asset_root != null:
		_t.check("%s identity origin and pivot" % name, asset_root.transform.is_equal_approx(Transform3D.IDENTITY))
	var first := true
	var bounds := AABB()
	var triangles := 0
	var vertices := 0
	var draws := 0
	var geometry_normals_ok := true
	for mesh_node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_t.check("%s %s has a mesh" % [name, mesh_node.name], mesh_node.mesh != null)
		if mesh_node.mesh == null:
			continue
		for surface in mesh_node.mesh.get_surface_count():
			draws += 1
			var arrays := mesh_node.mesh.surface_get_arrays(surface)
			var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			vertices += positions.size()
			triangles += (indices.size() if not indices.is_empty() else positions.size()) / 3
			_t.check("%s normals exported" % name, normals.size() == positions.size())
			for normal in normals:
				geometry_normals_ok = geometry_normals_ok and normal.is_finite() and absf(normal.length() - 1) < .01
			for position in positions:
				var p := mesh_node.global_transform * position
				geometry_normals_ok = geometry_normals_ok and p.is_finite()
				bounds = AABB(p, Vector3.ZERO) if first else bounds.expand(p)
				first = false
			var material := mesh_node.get_active_material(surface) as StandardMaterial3D
			_t.check("%s material survives import" % name, material != null and material.resource_name == spec.slot and not material.emission_enabled)
	var cap: Array = spec.cap
	_t.check("%s imported geometry fits %s" % [name, cap], not first and triangles > 0 and triangles <= cap[0] and vertices > 0 and vertices <= cap[1] and draws > 0 and draws <= cap[2])
	_t.check("%s finite geometry and unit normals" % name, geometry_normals_ok)
	_t.check("%s bounds %s match %s metres" % [name, bounds.size, spec.size], bounds.size.distance_to(spec.size) < .01)
	_t.check("%s origin has bottom Y=%.2f" % [name, spec.bottom], absf(bounds.position.y - spec.bottom) < .01)
	_t.check("%s footprint centred" % name, absf(bounds.get_center().x) < .01 and absf(bounds.get_center().z) < .01)
	for label: String in spec.sockets:
		var node := scene.find_child(label, true, false) as Node3D
		_t.check("%s socket %s imports" % [name, label], node != null)
		if node != null:
			_t.check("%s socket %s at %s with identity pivot" % [name, label, spec.sockets[label]], node.global_position.distance_to(spec.sockets[label]) < .001 and node.global_basis.is_equal_approx(Basis.IDENTITY))
	_t.check("%s collision-free scenery" % name, scene.find_children("*", "CollisionObject3D", true, false).is_empty() and scene.find_children("*", "CollisionShape3D", true, false).is_empty())
	_t.check("%s no active light" % name, scene.find_children("*", "Light3D", true, false).is_empty())
	print("MHS_ENGINE %s triangles=%d vertices=%d draws=%d bounds=%s" % [name, triangles, vertices, draws, bounds])
