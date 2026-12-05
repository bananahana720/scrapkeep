extends SceneTree

const T := preload("res://tests/support/t.gd")
const DIRECTORY := "res://assets/models/highdraft/"
const MAX_TRIANGLES := 1100
const MAX_VERTICES := 900
const MAX_SURFACES := 1
const PARTS := {
	"spool": ["Flange", "Barrel", "Feet"],
	"bearing": ["Foot", "SplitHousing", "InnerRing"],
	"fan": ["Bell", "Guards", "Blades", "Bracket"],
	"crate": ["Box", "Straps"],
	"pot": ["Tank", "Feet", "Hose"],
	"clamp": ["Stem", "Sockets"],
	"ballast": ["BeddedWedge"],
	"lamp_body": ["Cage", "Bracket"],
	"lamp_glass": ["Lens"],
	"sail": ["Mast", "Triangle", "BraceRods"],
	"bench": ["Top", "Feet", "Brace"],
}
const SOCKETS := {
	"spool": {"axle": Vector3(0, 1.4, 0), "line_out": Vector3(0, 1.4, -1.1)},
	"bearing": {"load_axis": Vector3(0, 0.9, 0)},
	"fan": {"hang": Vector3.ZERO, "rotor": Vector3(0, -1.8, 0)},
	"crate": {"carry_l": Vector3(-1, 0.8, 0), "carry_r": Vector3(1, 0.8, 0)},
	"pot": {"hose_out": Vector3(0.7, 1.6, 0)},
	"clamp": {"line_l": Vector3(-0.55, 1.3, 0), "line_r": Vector3(0.55, 1.3, 0)},
	"ballast": {"strap_a": Vector3(-0.6, 0.6, 0), "strap_b": Vector3(0.6, 0.6, 0)},
	"lamp_body": {"wall_mount": Vector3(0, 0.3, 0.3)},
	"lamp_glass": {"wall_mount": Vector3(0, 0.3, 0.3)},
	"sail": {"hinge": Vector3(0, 1.5, 0)},
	"bench": {"tool_rest": Vector3(0, 1.325, 0)},
}
const CLIPS := {"fan": {"spin_loop": 4.0}, "sail": {"fold": 0.5, "wind_loop": 3.0}}
var _t := T.new("dress_mhp_assets_test")
var checked := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var directory := OS.get_environment("SCRAPKEEP_MHP_ASSET_DIR")
	if directory.is_empty():
		directory = ProjectSettings.globalize_path(DIRECTORY)
	for key: String in PARTS:
		_inspect(key, directory.path_join("prop_%s.glb" % key))
	_t.check("all eleven required GLBs loaded, got %d" % checked, checked == 11)
	quit(_t.verdict())


func _inspect(key: String, path: String) -> void:
	_t.check("%s required GLB exists" % key, FileAccess.file_exists(path))
	if not FileAccess.file_exists(path):
		return
	var state := GLTFState.new()
	var document := GLTFDocument.new()
	var error := document.append_from_file(path, state)
	_t.check("%s GLB parses" % key, error == OK)
	if error != OK:
		return
	var scene := document.generate_scene(state) as Node3D
	_t.check("%s generates a Godot scene" % key, scene != null)
	if scene == null:
		return
	checked += 1
	root.add_child(scene)
	var json: Dictionary = state.json
	var raw_triangles := 0
	var raw_vertices := 0
	var raw_surfaces := 0
	var accessors: Array = json.get("accessors", [])
	for mesh: Dictionary in json.get("meshes", []):
		for primitive: Dictionary in mesh.get("primitives", []):
			_t.check("%s triangle primitive" % key, int(primitive.get("mode", 4)) == 4)
			var positions := int(primitive.get("attributes", {}).get("POSITION", -1))
			_t.check("%s POSITION accessor exists" % key, positions >= 0)
			if positions >= 0:
				raw_vertices += int(accessors[positions].get("count", 0))
			var indices := int(primitive.get("indices", -1))
			raw_triangles += int(accessors[indices].get("count", 0)) / 3 if indices >= 0 else int(accessors[positions].get("count", 0)) / 3
			raw_surfaces += 1
	var triangles := 0
	var vertices := 0
	var surfaces := 0
	var box := AABB()
	var first := true
	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	_t.check("%s merged single mesh" % key, meshes.size() == 1)
	for mesh: MeshInstance3D in meshes:
		for surface in mesh.mesh.get_surface_count():
			surfaces += 1
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			vertices += pos.size()
			triangles += idx.size() / 3 if not idx.is_empty() else pos.size() / 3
			var material := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			var slot := "glass" if key == "lamp_glass" else "paint"
			_t.check("%s existing %s family, no emission" % [key, slot],
				material != null and material.resource_name == slot and not material.emission_enabled)
			if material != null:
				var roughness := 0.35 if key == "lamp_glass" else (0.95 if key == "ballast" else 0.8)
				_t.check("%s family roughness" % key,
					absf(material.roughness - roughness) < 0.005)
				_t.check("%s no new surface atlas" % key, material.albedo_texture == null)
				if key != "lamp_glass":
					_t.check("%s one surface retains vertex tints" % key,
						arrays[Mesh.ARRAY_COLOR] != null and arrays[Mesh.ARRAY_COLOR].size() == pos.size())
			for v in pos:
				var world: Vector3 = mesh.global_transform * v
				box = AABB(world, Vector3.ZERO) if first else box.expand(world)
				first = false
	_t.check("%s triangles %d raw / %d imported <= %d" % [key, raw_triangles, triangles, MAX_TRIANGLES],
		raw_triangles > 0 and raw_triangles <= MAX_TRIANGLES and triangles == raw_triangles)
	_t.check("%s vertices %d raw / %d imported <= %d" % [key, raw_vertices, vertices, MAX_VERTICES],
		raw_vertices > 0 and raw_vertices <= MAX_VERTICES and vertices <= MAX_VERTICES)
	_t.check("%s surfaces %d raw / %d imported, one material" % [key, raw_surfaces, surfaces],
		raw_surfaces == MAX_SURFACES and surfaces == MAX_SURFACES and json.get("materials", []).size() == 1)
	print("MHP_BUDGET %s T=%d V=%d surfaces=%d materials=%d bytes=%d bounds=%s" %
		[key, raw_triangles, raw_vertices, raw_surfaces, json.get("materials", []).size(), FileAccess.get_file_as_bytes(path).size(), box])
	var names := {}
	for node: Dictionary in json.get("nodes", []):
		var name: String = node.get("name", "")
		_t.check("%s unique node %s" % [key, name], not names.has(name))
		names[name] = node
	for part: String in PARTS[key]:
		_t.check("%s named part %s retained" % [key, part], names.has(part) and scene.find_child(part, true, false) != null)
	for socket: String in SOCKETS[key]:
		var node := scene.find_child(socket, true, false) as Node3D
		var wanted: Vector3 = SOCKETS[key][socket]
		_t.check("%s socket %s at %s" % [key, socket, wanted],
			node != null and node.global_position.distance_to(wanted) < 0.001)
	var asset_root := scene.find_child("prop_" + key, true, false) as Node3D
	if asset_root == null and str(scene.name) == "prop_" + key:
		asset_root = scene
	_t.check("%s identity origin and pivot" % key, asset_root != null and asset_root.transform.is_equal_approx(Transform3D.IDENTITY))
	_t.check("%s no authored collision" % key, scene.find_children("*", "CollisionObject3D", true, false).is_empty())
	if key == "fan":
		_t.check("fan top suspension origin", absf(box.end.y) < 0.001 and box.position.y < -3.2)
	elif key not in ["lamp_glass", "sail"]:
		_t.check("%s bottom at Y=0" % key, absf(box.position.y) < 0.001)
	if key == "clamp":
		_t.check("clamp inside 1.6 x 1.5 x 0.6 m envelope",
			box.size.x <= 1.601 and box.size.y <= 1.501 and box.size.z <= 0.601)
	if CLIPS.has(key):
		var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_t.check("%s one rigid skin with animation player" % key, player != null and json.get("skins", []).size() == 1)
		if player != null:
			for clip: String in CLIPS[key]:
				_t.check("%s clip %s exists" % [key, clip], player.has_animation(clip))
				if player.has_animation(clip):
					var animation := player.get_animation(clip)
					_t.check("%s %s length %.3f seconds" % [key, clip, animation.length],
						absf(animation.length - float(CLIPS[key][clip])) < 0.002)
		for animation: Dictionary in json.get("animations", []):
			for channel: Dictionary in animation.get("channels", []):
				var target: Dictionary = channel.get("target", {})
				var node: Dictionary = json.nodes[int(target.get("node", 0))]
				_t.check("%s no root motion" % key, node.get("name", "") in ["Motion", "Static"])
	else:
		_t.check("%s static rest pose" % key, json.get("animations", []).is_empty() and json.get("skins", []).is_empty())
	scene.free()
