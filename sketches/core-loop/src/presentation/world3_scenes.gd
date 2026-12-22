extends RefCounted

const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const MODEL_DIR := "res://assets/models/world_three/"
const IRON_NORMAL := "res://assets/textures/pbr/w3_cast_bronze_normal.png"
const IRON_ROUGH := "res://assets/textures/pbr/w3_cast_bronze_roughness.png"
const ROPE_NORMAL := "res://assets/textures/pbr/w3_tarred_rope_normal.png"
const ROPE_ROUGH := "res://assets/textures/pbr/w3_tarred_rope_roughness.png"
const LOD_RANGES := [
	[0.0, 62.0],
	[56.0, 185.0],
	[175.0, 460.0],
]

# Data rows for World 3 work scenes (zero colliders; final placement owned by each park).
const SCENES := [
	{
		"id": "rope_walk",
		"marker_row": "tram_halt",
		"model": "w3_rope_walk",
		"at": Vector2(24.0, -438.0),
		"yaw_deg": 0.0,
		"slope_span_z": 24.0,
		"node_materials": {
			"Hit_wheel": "iron",
			"Hit_strands": "hemp",
		},
	},
	{
		"id": "lightning_hut",
		"marker_row": "yard",
		"model": "w3_lightning_hut",
		"at": Vector2(24.0, -258.0),
		"yaw_deg": -150.3,
		"y_offset": 0.36,
		"slope_span_z": 0.0,
		"door_patch": {"at": Vector3(-0.08, 0.125, 2.10), "size": Vector2(4.2, 3.6), "color": Color(1.0, 0.72, 0.28, 0.44)},
		"node_materials": {
			"Lamp": "amber_lamp",
		},
	},
	{
		"id": "net_frame",
		"marker_row": "loom_deck",
		"model": "w3_net_frame",
		"at": Vector2(28.0, 92.0),
		"yaw_deg": -135.0,
		"slope_span_z": 3.0,
		"node_materials": {
			"Hit_frame": "hemp",
		},
	},
]


static func place(parent: Node3D, map, ground: Callable) -> Node3D:
	if not ("park" in map) or not (map.park is Dictionary):
		return null
	var row_ids := {}
	for row: Dictionary in (map.park as Dictionary).get("park_rows", []):
		row_ids[String(row.get("id", ""))] = true
	var holder: Node3D = null
	for spec: Dictionary in SCENES:
		if not row_ids.has(String(spec["marker_row"])):
			continue
		var built := _build_scene(spec, map, ground)
		if built == null:
			continue
		if holder == null:
			holder = Node3D.new()
			holder.name = "WorldThreeScenes"
			parent.add_child(holder)
		holder.add_child(built)
	return holder


static func _build_scene(spec: Dictionary, map, ground: Callable) -> Node3D:
	var model := String(spec["model"])
	var near_path := MODEL_DIR + model + ".glb"
	if not ResourceLoader.exists(near_path):
		return null
	var at: Vector2 = spec["at"]
	var yaw := deg_to_rad(float(spec.get("yaw_deg", 0.0)))
	var by := _ground_y(ground, map, at.x, at.y)
	var pitch := 0.0
	var span := float(spec.get("slope_span_z", 0.0))
	if span > 0.0:
		var fwd := Vector2(sin(yaw), cos(yaw)) * (span * 0.5)
		var y_back := _ground_y(ground, map, at.x - fwd.x, at.y - fwd.y)
		var y_front := _ground_y(ground, map, at.x + fwd.x, at.y + fwd.y)
		pitch = atan2(y_back - y_front, span)

	var node := Node3D.new()
	node.name = "Scene_" + String(spec["id"])
	node.position = Vector3(at.x, by + float(spec.get("y_offset", 0.0)), at.y)
	node.rotation = Vector3(pitch, yaw, 0.0)

	var mat_cache := {}
	var suffixes := PackedStringArray(["", "_lod1", "_lod2"])
	for lvl in suffixes.size():
		var path: String = MODEL_DIR + model + suffixes[lvl] + ".glb"
		if not ResourceLoader.exists(path):
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			continue
		var inst := packed.instantiate() as Node3D
		inst.name = "Lod%d" % lvl
		CampSurfaces.apply_to_node(inst, 3, false)
		_apply_node_materials(inst, spec.get("node_materials", {}), mat_cache)
		var bounds: Array = LOD_RANGES[lvl]
		for child in inst.find_children("*", "GeometryInstance3D", true, false):
			var gi := child as GeometryInstance3D
			gi.visibility_range_begin = float(bounds[0])
			gi.visibility_range_end = float(bounds[1])
			gi.visibility_range_begin_margin = 4.0 if lvl > 0 else 0.0
			gi.visibility_range_end_margin = 4.0
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lvl == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(inst)
	if spec.has("door_patch"):
		var dp: Dictionary = spec["door_patch"]
		node.add_child(_build_warm_patch(dp["at"], dp["size"], dp["color"]))
	return node


static func _build_warm_patch(at: Vector3, sz: Vector2, col: Color) -> MeshInstance3D:
	var grad := Gradient.new()
	grad.set_color(0, col)
	grad.set_color(1, Color(col.r, col.g, col.b, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.35)
	tex.fill_to = Vector2(0.5, 1.0)
	tex.width = 128
	tex.height = 128
	var mat := StandardMaterial3D.new()
	mat.resource_name = "w3_scene_door_patch"
	mat.albedo_texture = tex
	mat.albedo_color = Color.WHITE
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var qm := PlaneMesh.new()
	qm.size = sz
	var mi := MeshInstance3D.new()
	mi.name = "DoorWarmPatch"
	mi.mesh = qm
	mi.position = at
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _apply_node_materials(inst: Node3D, overrides: Dictionary, mat_cache: Dictionary) -> void:
	for node_name: String in overrides.keys():
		var kind := String(overrides[node_name])
		var mat := _scene_material(kind, mat_cache)
		if mat == null:
			continue
		var target := inst.find_child(node_name, true, false) as MeshInstance3D
		if target == null or target.mesh == null:
			continue
		for s in target.mesh.get_surface_count():
			target.set_surface_override_material(s, mat)


static func _scene_material(kind: String, mat_cache: Dictionary) -> StandardMaterial3D:
	if mat_cache.has(kind):
		return mat_cache[kind] as StandardMaterial3D
	var mat: StandardMaterial3D = null
	if kind == "iron":
		mat = _pbr_vc_mat("w3_scene_iron", Color(1.0, 1.0, 1.0), 0.50, 0.72, IRON_NORMAL, IRON_ROUGH, 2.4, 0.45, true)
	elif kind == "hemp":
		mat = _pbr_vc_mat("w3_scene_hemp", Color(1.06, 0.94, 0.80), 0.88, 0.0, ROPE_NORMAL, ROPE_ROUGH, 1.0, 0.95, false)
	elif kind == "amber_lamp":
		mat = StandardMaterial3D.new()
		mat.resource_name = "w3_scene_amber_lamp"
		mat.albedo_color = Color(0.98, 0.76, 0.34)
		mat.emission_enabled = true
		mat.emission = Color(0.96, 0.66, 0.22)
		FlashGuard.set_emission(mat, 1.35, 1.8)
		mat.roughness = 0.55
		mat.metallic = 0.0
	if mat != null:
		mat_cache[kind] = mat
	return mat


static func _pbr_vc_mat(label: String, tint: Color, rough: float, metal: float, n_path: String, r_path: String, tile: float, n_scale: float, triplanar: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = label
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = tint
	mat.roughness = rough
	mat.metallic = metal
	mat.uv1_triplanar = triplanar
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3.ONE / tile if triplanar else Vector3.ONE
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if ResourceLoader.exists(n_path):
		mat.normal_enabled = true
		mat.normal_texture = load(n_path) as Texture2D
		mat.normal_scale = n_scale
	if ResourceLoader.exists(r_path):
		mat.roughness_texture = load(r_path) as Texture2D
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return mat


static func _ground_y(ground: Callable, map, x: float, z: float) -> float:
	if ground.is_valid():
		return (ground.call(x, z, 0.0) as Vector3).y
	if map != null and map.has_method("sample"):
		return float(map.sample(x, z)[0])
	return 0.0
