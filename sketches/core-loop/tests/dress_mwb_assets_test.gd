extends SceneTree

const T := preload("res://tests/support/t.gd")
const SLOTS := ["ancient_enamel", "rubber", "ancient_light", "bare_metal", "mantle_tool", "pilot"]
const SEATS := [Vector3(1.735, 2.97, 0), Vector3(-0.665, 2.97, 1.385641), Vector3(-0.665, 2.97, -1.385641)]
const SPECS := [
	{"file": "warden_mantle_hand.glb", "root": "MantleHand", "cap": [6000, 11200, 5],
	"paths": ["MountBody", "MountBody/HandWrist", "MountBody/HandThreeFingers"]},
	{"file": "warden_mantle_choir.glb", "root": "MantleChoir", "cap": [1100, 1700, 7],
	"paths": ["MountBody", "MountBody/ChoirRearComb", "MountBody/ChoirFiveHorns", "MountArmL", "MountArmL/ChoirShoeL", "MountArmR", "MountArmR/ChoirShoeR"]}
]
var _t := T.new("dress_mwb_assets_test")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for spec in SPECS:
		_check_asset(spec)
	quit(_t.verdict())


func _check_asset(spec: Dictionary) -> void:
	var directory := OS.get_environment("MWB_ASSET_DIR")
	if directory.is_empty():
		directory = ProjectSettings.globalize_path("res://assets/models")
	var path: String = directory.path_join(spec.file)
	_t.check(spec.file + " exists", FileAccess.file_exists(path))
	if not FileAccess.file_exists(path):
		return
	var state := GLTFState.new()
	var document := GLTFDocument.new()
	var err := document.append_from_file(path, state)
	_t.check(spec.file + " GLTF import", err == OK)
	if err != OK:
		return
	var imported := document.generate_scene(state) as Node3D
	_t.check(spec.file + " scene generated", imported != null)
	if imported == null:
		return
	root.add_child(imported)
	var scene := imported if String(imported.name) == spec.root else imported.get_node_or_null(NodePath(spec.root)) as Node3D
	_t.check(spec.file + " authored root exists", scene != null)
	if scene == null:
		imported.free()
		return
	_t.check(spec.file + " identity named root", String(scene.name) == spec.root and scene.transform.is_equal_approx(Transform3D.IDENTITY))
	for required: String in spec.paths:
		var node := scene.get_node_or_null(NodePath(required)) as Node3D
		_t.check(spec.file + " node/socket " + required, node != null)
		if node != null:
			_t.check(required + " identity attachment-local transform", node.transform.is_equal_approx(Transform3D.IDENTITY))
	var views := scene.find_children("*", "MeshInstance3D", true, false)
	_t.check(spec.file + " exact named mesh count", views.size() == (2 if spec.root == "MantleHand" else 4))
	_t.check(spec.file + " static scenery only", scene.find_children("*", "Skeleton3D", true, false).is_empty() and scene.find_children("*", "AnimationPlayer", true, false).is_empty() and scene.find_children("*", "CollisionObject3D", true, false).is_empty())
	var surfaces := 0
	var triangles := 0
	var vertices := 0
	var materials := {}
	var clearance := INF
	var fingers := [AABB(), AABB(), AABB()]
	var finger_seen := [false, false, false]
	var finger_lanes_ok := true
	var horn_bounds := [AABB(), AABB(), AABB(), AABB(), AABB()]
	var horn_seen := [false, false, false, false, false]
	var horn_lanes_ok := true
	var working_horns := {}
	for view: MeshInstance3D in views:
		_t.check("no reserved Shutter prefix", not String(view.name).begins_with("Shutter"))
		var attachment := Transform3D.IDENTITY
		if view.get_parent().name == "MountArmL":
			attachment.origin = Vector3(0, .6075, -.6075)
		elif view.get_parent().name == "MountArmR":
			attachment.origin = Vector3(0, .6075, .6075)
		for surface in view.mesh.get_surface_count():
			surfaces += 1
			var arrays := view.mesh.surface_get_arrays(surface)
			var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			vertices += pos.size()
			triangles += indices.size() / 3 if not indices.is_empty() else pos.size() / 3
			var mat := view.mesh.surface_get_material(surface)
			_t.check("approved material slot", mat != null and mat.resource_name in SLOTS)
			if mat != null:
				materials[mat.resource_name] = true
				_t.check("opaque material", mat is BaseMaterial3D and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)
			var faces: PackedVector3Array = view.mesh.get_faces() if view.mesh.get_surface_count() == 1 else _surface_faces(pos, indices)
			for j in range(0, faces.size(), 3):
				var a: Vector3 = attachment * view.global_transform * faces[j]
				var b: Vector3 = attachment * view.global_transform * faces[j + 1]
				var c: Vector3 = attachment * view.global_transform * faces[j + 2]
				for seat: Vector3 in SEATS:
					clearance = minf(clearance, _triangle_distance(seat, a, b, c) - 1.3)
			if view.name == "HandThreeFingers":
				for p: Vector3 in pos:
					var lane := roundi(p.z) + 1
					finger_lanes_ok = finger_lanes_ok and lane in [0, 1, 2] and absf(p.z - float(lane - 1)) <= .251
					if lane in [0, 1, 2]:
						fingers[lane] = fingers[lane].expand(p) if finger_seen[lane] else AABB(p, Vector3.ZERO)
						finger_seen[lane] = true
			if view.name == "ChoirFiveHorns":
				for p: Vector3 in pos:
					var lane := roundi(p.z / .88) + 2
					horn_lanes_ok = horn_lanes_ok and lane in [0, 1, 2, 3, 4] and absf(p.z - float(lane - 2) * .88) <= .351
					if lane in [0, 1, 2, 3, 4]:
						horn_bounds[lane] = horn_bounds[lane].expand(p) if horn_seen[lane] else AABB(p, Vector3.ZERO)
						horn_seen[lane] = true
						if mat != null and mat.resource_name == "mantle_tool":
							working_horns[lane] = true
	# quirk: Godot's importer may weld identical vertices, so the exported accessors are counted too.
	var bytes := FileAccess.get_file_as_bytes(path)
	var gltf: Dictionary = JSON.parse_string(bytes.slice(20, 20 + bytes.decode_u32(12)).get_string_from_utf8())
	var exported := [0, 0, 0]
	for node: Dictionary in gltf.get("nodes", []):
		if not node.has("mesh"):
			continue
		var mesh: Dictionary = gltf.meshes[node.mesh]
		for primitive: Dictionary in mesh.primitives:
			exported[0] += int(gltf.accessors[primitive.indices].count) / 3
			exported[1] += int(gltf.accessors[primitive.attributes.POSITION].count)
			exported[2] += 1
	for i in 3:
		_t.check("%s exported budget %d/%d" % [spec.file, exported[i], spec.cap[i]], exported[i] > 0 and exported[i] <= spec.cap[i] and exported[i] <= [6000, 11200, 18][i])
	_t.check("five material maximum and separate tool/seam slots", materials.size() <= 5 and materials.has("mantle_tool") and materials.has("ancient_light"))
	_t.check("Godot geometry agrees with export", triangles == exported[0] and surfaces == exported[2] and vertices <= exported[1])
	for material: Dictionary in gltf.get("materials", []):
		if material.name == "mantle_tool":
			var factor: Array = material.pbrMetallicRoughness.get("baseColorFactor", [1, 1, 1, 1])
			_t.check("working pads rest dark until charge wiring", factor.size() == 4 and is_zero_approx(float(factor[0])) and is_zero_approx(float(factor[1])) and is_zero_approx(float(factor[2])) and is_equal_approx(float(factor[3]), 1.0))
	_t.check("no exported rig or animation", gltf.get("skins", []).is_empty() and gltf.get("animations", []).is_empty())
	_t.check("%s triangle lens-seat clearance %.4fm >= .15m" % [spec.file, clearance], clearance >= .15 - .0001)
	if spec.root == "MantleHand":
		_t.check("three separated finger lanes", finger_lanes_ok)
		var wrist := scene.get_node_or_null("MountBody/HandWrist") as MeshInstance3D
		if wrist != null:
			var wrist_faces := wrist.mesh.get_faces()
			for z in [-1.0, 0.0, 1.0]:
				var contact := INF
				for j in range(0, wrist_faces.size(), 3):
					contact = minf(contact, _triangle_distance(Vector3(-2.95, 3.7, z), wrist_faces[j], wrist_faces[j + 1], wrist_faces[j + 2]))
				_t.check("finger %.0f contacts cast wrist sill" % z, contact < .001)
		for i in 3:
			_t.check("finger %d height and cast width" % i, finger_seen[i] and absf(fingers[i].position.y - 1.6) < .001 and absf(fingers[i].end.y - 3.7) < .001 and fingers[i].size.z >= .45 and fingers[i].size.z <= .55)
		_t.check("finger daylight >= .45m", fingers[1].position.z - fingers[0].end.z >= .45 and fingers[2].position.z - fingers[1].end.z >= .45)
	else:
		_t.check("five separated horn lanes", horn_lanes_ok)
		for i in 5:
			_t.check("horn %d stepped height and .7m diameter" % i, horn_seen[i] and absf(horn_bounds[i].position.y - 3.3) < .001 and absf(horn_bounds[i].end.y - (4.2 + .45 * i)) < .001 and absf(horn_bounds[i].size.z - .7) < .001)
		_t.check("only horns 0,2,4 carry working diaphragms", working_horns.size() == 3 and working_horns.has(0) and working_horns.has(2) and working_horns.has(4))
	print("MWB_COUNTS %s T=%d V=%d D=%d M=%d" % [spec.file, exported[0], exported[1], exported[2], materials.size()])
	imported.free()


func _surface_faces(pos: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	if indices.is_empty():
		return pos
	for index: int in indices:
		result.append(pos[index])
	return result


func _triangle_distance(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var ac := c - a
	var normal := ab.cross(ac)
	var best := minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)), minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)), p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a))))
	if normal.length_squared() < .0000000001:
		return best
	normal = normal.normalized()
	var q := p - normal * (p - a).dot(normal)
	var denominator := ab.dot(ab) * ac.dot(ac) - ab.dot(ac) * ab.dot(ac)
	if absf(denominator) < .0000000001:
		return best
	var u := (ac.dot(ac) * (q - a).dot(ab) - ab.dot(ac) * (q - a).dot(ac)) / denominator
	var v := (ab.dot(ab) * (q - a).dot(ac) - ab.dot(ac) * (q - a).dot(ab)) / denominator
	if u >= 0 and v >= 0 and u + v <= 1:
		best = minf(best, p.distance_to(q))
	return best
