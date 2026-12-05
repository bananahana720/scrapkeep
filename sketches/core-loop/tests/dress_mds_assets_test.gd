extends SceneTree

const T := preload("res://tests/support/t.gd")
const BASE := "res://assets/models/dig_stone"
const SPECS := {
	"cut_face_long": ["CutFace", Vector3(8, 4, 2), {"socket_chain_l": Vector3(-4, 0, 0), "socket_chain_r": Vector3(4, 0, 0)}],
	"cut_face_scoop": ["CutScoop", Vector3(6, 4, 2.5), {"socket_chain_l": Vector3(-3, 0, 0), "socket_chain_r": Vector3(3, 0, 0)}],
	"rubble_cluster": ["Rubble", Vector3(3, 1, 2.5), {"socket_ground": Vector3.ZERO}],
	"breach_socket": ["SocketCut", Vector3(8, 1, 8), {"socket_plate": Vector3.ZERO, "socket_landing_preview": Vector3(0, -5, -8)}],
	"bed_floor": ["FloorStudy", Vector3(8, 1, 8), {}],
	"bed_cut": ["CutStudy", Vector3(8, 4, 8), {}],
	"bed_rubble": ["RubbleStudy", Vector3(8, 1.8, 8), {}],
	"bed_recess": ["RecessStudy", Vector3(8, 4, 8), {}],
}
const BEDS := "const float BEDS[8] = float[8](1.7, 0.8, 2.6, 1.1, 0.6, 2.1, 1.4, 0.9);"
const W50_SCENERY := ["basalt_column_rib.glb", "copper_vein_face.glb", "moab_arch.glb"]
var _t := T.new("dress_mds_assets_test")
var model_dir := BASE


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mds-model-dir="):
			model_dir = arg.trim_prefix("--mds-model-dir=")
	call_deferred("_run")


func _walk(node: Node) -> Array[Node]:
	var out: Array[Node] = [node]
	for child in node.get_children():
		out.append_array(_walk(child))
	return out


func _contains_origin(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var p := Vector2(a.x, a.z)
	var u := Vector2(b.x, b.z) - p
	var v := Vector2(c.x, c.z) - p
	var determinant := u.cross(v)
	if absf(determinant) < 0.000001:
		return false
	var s := (-p).cross(v) / determinant
	var t := u.cross(-p) / determinant
	return s >= -0.00001 and t >= -0.00001 and s + t <= 1.00001


func _asset(name: String, manifest: Dictionary) -> void:
	var path := model_dir.path_join(name + ".glb")
	_t.check(name + " GLB exists", FileAccess.file_exists(path))
	if not FileAccess.file_exists(path):
		return
	var state := GLTFState.new()
	var doc := GLTFDocument.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(path), state)
	_t.check(name + " GLB imports", err == OK)
	if err != OK:
		return
	var scene := doc.generate_scene(state) as Node3D
	_t.check(name + " scene generates", scene != null)
	if scene == null:
		return
	root.add_child(scene)
	var nodes := _walk(scene)
	var named := {}
	var mesh_count := 0
	var triangles := 0
	var vertices := 0
	var draws := 0
	var materials := {}
	var bounds := AABB()
	var first := true
	var no_plug := true
	var min_radius := INF
	var floor_low := INF
	var floor_high := -INF
	for node in nodes:
		named[String(node.name)] = node
		_t.check(name + " cosmetic static node " + String(node.name), not (node is CollisionObject3D or node is CollisionShape3D or node is Light3D or node is Camera3D or node is AnimationPlayer))
		if node is MeshInstance3D:
			mesh_count += 1
			var view := node as MeshInstance3D
			_t.check(name + " applied mesh transform", view.transform.is_equal_approx(Transform3D.IDENTITY))
			for s in view.mesh.get_surface_count():
				draws += 1
				_t.check(name + " triangle surface", view.mesh.surface_get_primitive_type(s) == Mesh.PRIMITIVE_TRIANGLES)
				var arrays := view.mesh.surface_get_arrays(s)
				var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
				var count := indices.size() if indices.size() > 0 else pos.size()
				triangles += count / 3
				vertices += pos.size()
				var mat := view.mesh.surface_get_material(s)
				_t.check(name + " named stone slot", mat != null and mat.resource_name == "stone")
				if mat != null:
					materials[mat.get_instance_id()] = true
					if mat is BaseMaterial3D:
						_t.check(name + " roughness 0.95", absf(mat.roughness - 0.95) < 0.001)
				for p in pos:
					var w := view.global_transform * p
					bounds = AABB(w, Vector3.ZERO) if first else bounds.expand(w)
					first = false
					min_radius = minf(min_radius, Vector2(w.x, w.z).length())
					if w.y > 0.85:
						floor_low = minf(floor_low, w.y)
						floor_high = maxf(floor_high, w.y)
				if name == "breach_socket":
					for k in range(0, count, 3):
						var a := indices[k] if indices.size() > 0 else k
						var b := indices[k + 1] if indices.size() > 0 else k + 1
						var c := indices[k + 2] if indices.size() > 0 else k + 2
						no_plug = no_plug and not _contains_origin(pos[a], pos[b], pos[c])
	var spec: Array = SPECS[name]
	_t.check(name + " exact root/part and one mesh", mesh_count == 1 and named.has(name) and named.has(spec[0]))
	_t.check(name + " landform budget 8000 triangles / 24000 imported vertices / 1 draw / 1 material",
		triangles > 0 and triangles <= 8000 and vertices > 0 and vertices <= 24000 and draws == 1 and materials.size() == 1)
	_t.check(name + " specified metre bounds", (bounds.size - spec[1]).length() < 0.005)
	var want_min := -1.0 if name == "breach_socket" else 0.0
	_t.check(name + " authored origin", absf(bounds.position.y - want_min) < 0.002 and absf(bounds.get_center().x) < 0.002 and absf(bounds.get_center().z) < 0.002)
	for socket in spec[2]:
		_t.check(name + " required " + socket, named.has(socket))
		if named.has(socket):
			var socket_node := named[socket] as Node3D
			_t.check(name + " " + socket + " metre position",
				socket_node != null and (socket_node.global_position - spec[2][socket]).length() < 0.002)
	if name.begins_with("bed_"):
		_t.check(name + " study has no gameplay sockets", nodes.filter(func(n): return String(n.name).begins_with("socket_")).is_empty())
	if name == "rubble_cluster":
		_t.check("rubble target at most 600 triangles", triangles <= 600)
	if name == "bed_floor":
		_t.check("floor broad relief at most 0.08 m", floor_high - floor_low <= 0.0801)
	if name == "breach_socket":
		_t.check("socket open 6 m throat, no floor plug", min_radius >= 2.999 and no_plug)
	if manifest.has(name):
		var row: Dictionary = manifest[name]
		_t.check(name + " manifest matches GLB bytes", row.get("sha256", "") == FileAccess.get_sha256(path))
		_t.check(name + " manifest geometry counts", row.get("triangles", -1) == triangles and row.get("surfaces", -1) == draws)
	else:
		_t.check(name + " manifest row exists", false)
	print("MDS_BUDGET %s: %d triangles, %d imported vertices, %d draws, %d materials" % [name, triangles, vertices, draws, materials.size()])
	scene.free()


func _run() -> void:
	var manifest_path := model_dir.path_join("manifest.json")
	var rows := {}
	_t.check("manifest exists", FileAccess.file_exists(manifest_path))
	if FileAccess.file_exists(manifest_path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
		_t.check("manifest parses", parsed is Dictionary and parsed.get("assets", []) is Array)
		if parsed is Dictionary:
			for row in parsed.get("assets", []):
				rows[String(row.get("root", ""))] = row
	_t.check("manifest has eight required assets", rows.size() == 8)
	var inventory := DirAccess.get_files_at(model_dir)
	var glbs := Array(inventory).filter(func(p): return p.ends_with(".glb") and not p in W50_SCENERY)
	_t.check("every exported GLB is covered by this test", glbs.size() == 8)
	for name in SPECS:
		_asset(name, rows)
	var material := load("res://assets/materials/dig_stone/stone.tres") as ShaderMaterial
	_t.check("single shared stone material loads", material != null and material.resource_name == "stone")
	if material != null:
		_t.check("shared eight-entry beds evaluate in world position", material.shader != null and material.shader.code.contains(BEDS) and material.shader.code.contains("MODEL_MATRIX"))
		for parameter in ["tex_tone", "tex_grain"]:
			var texture := material.get_shader_parameter(parameter) as Texture2D
			_t.check(parameter + " existing texture at most 2048 px", texture != null and texture.get_width() <= 2048 and texture.get_height() <= 2048)
	quit(_t.verdict())
