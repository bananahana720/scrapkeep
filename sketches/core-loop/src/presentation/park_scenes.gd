extends RefCounted

const FlashGuard := preload("res://src/core/flash_guard.gd")
const BULB_NORMAL := preload("res://assets/textures/pbr/w1_window_glass_normal.png")
const BULB_ROUGH := preload("res://assets/textures/pbr/w1_window_glass_roughness.png")

# Loads real-size storytelling scenes declared under "scenes" in src/world/park/props/park_<name>.json.
# Each scene preserves its Hit_<what> pivot child (origin on real hinge, local X axis) so touch/physics
# code can swing, roll, spin, or snap it without rebuilding meshes. Each mesh is one surface: the kinds of surface
# share one atlas (a band per kind) and each part's tint is in its vertex colours, so every mesh costs one draw.

const ATLAS_SLOT := "scene_atlas"
const ATLAS := "res://assets/models/park/scenes/dam/dam_scene_atlas_%s.png"
# Above 1 so that a vertex colour, which stops at 1, can hold the palest tint; build_dam_scenes.py divides by it.
const ALBEDO_SCALE := 1.5

const LOD_RANGES := [
	[0.0, 48.0, 0.0, 6.0],
	[48.0, 110.0, 6.0, 8.0],
	[110.0, 280.0, 8.0, 16.0],
]

static var _mat_cache := {}
static var _scene_cache := {}
static var _lamp_pool: Node3D = null
static var _lamps: Array[OmniLight3D] = []


static func reset_cache() -> void:
	_mat_cache.clear()
	_scene_cache.clear()
	dark()
	if _lamp_pool != null and not is_instance_valid(_lamp_pool):
		_lamp_pool = null
		_lamps.clear()


## Puts the scenes' lamps out. They stay for the next park.
static func dark() -> void:
	for light in _lamps:
		if is_instance_valid(light):
			light.visible = false
			light.light_energy = 0.0


## The lamps hang under `lamp_host`, which has to outlive the park: a light freed with its stage crashes the renderer.
static func attach_for_map(parent: Node3D, map_id: String, rows: Array, ground: Callable, lamp_host: Node = null) -> Array[Node3D]:
	var built: Array[Node3D] = []
	if rows.is_empty():
		return built
	var park_key := map_id.trim_prefix("park_")
	for row in rows:
		if not (row is Dictionary):
			continue
		var sid := String(row.get("id", ""))
		var at_arr = row.get("at", [])
		if sid.is_empty() or not (at_arr is Array) or at_arr.size() < 2:
			continue
		var x := float(at_arr[0])
		var z := float(at_arr[1])
		var y: float = (ground.call(x, z, 0.0) as Vector3).y if ground.is_valid() else 0.0
		var holder := Node3D.new()
		holder.name = "Scene_" + sid
		holder.position = Vector3(x, y, z)
		holder.rotation.y = deg_to_rad(float(row.get("yaw_deg", 0.0)))
		holder.set_meta("scene_id", sid)
		holder.set_meta("hit_node", String(row.get("hit_node", "")))
		holder.set_meta("hit_kind", String(row.get("hit_kind", "")))
		holder.set_meta("hit_axis", String(row.get("hit_axis", "x")))
		if row.has("needle_full_deg"):
			holder.set_meta("needle_full_deg", float(row.get("needle_full_deg", 0.0)))
		if row.has("needle_empty_deg"):
			holder.set_meta("needle_empty_deg", float(row.get("needle_empty_deg", 165.0)))
		var added := 0
		for lod in 3:
			var suf := "_lod1" if lod == 1 else ("_lod2" if lod == 2 else "")
			var path := "res://assets/models/park/scenes/%s/%s%s.glb" % [park_key, sid, suf]
			var packed := _load_packed(path)
			if packed == null:
				continue
			var inst := packed.instantiate() as Node3D
			inst.name = "%s_lod%d" % [sid, lod]
			_dress_instance(inst, lod)
			holder.add_child(inst)
			added += 1
		if added == 0:
			holder.free()
			continue
		if row.get("lamp") is Dictionary:
			_attach_lamp(parent if lamp_host == null else lamp_host, holder, row.get("lamp") as Dictionary)
		parent.add_child(holder)
		built.append(holder)
	return built


## Turns a gauge scene's Hit_needle child around its dial normal (hit_axis) from empty (0.0) to full (1.0).
static func set_needle_level(holder: Node3D, level_01: float) -> bool:
	var hit_name := String(holder.get_meta("hit_node", ""))
	if hit_name.is_empty():
		return false
	var axis := String(holder.get_meta("hit_axis", "z"))
	var full_deg := float(holder.get_meta("needle_full_deg", 0.0))
	var empty_deg := float(holder.get_meta("needle_empty_deg", 165.0))
	var ang := deg_to_rad(lerpf(empty_deg, full_deg, clampf(level_01, 0.0, 1.0)))
	var found := false
	for node: Node3D in holder.find_children(hit_name, "Node3D", true, false):
		if axis == "x":
			node.rotation.x = ang
		elif axis == "y":
			node.rotation.y = ang
		else:
			node.rotation.z = ang
		found = true
	return found


static func _attach_lamp(pool_parent: Node, holder: Node3D, spec: Dictionary) -> void:
	var at_arr = spec.get("at", [])
	if not (at_arr is Array) or at_arr.size() < 3:
		return
	var pos := Vector3(float(at_arr[0]), float(at_arr[1]), float(at_arr[2]))
	var col := Color.html(String(spec.get("color", "#ffcf8c")))
	var bulb := MeshInstance3D.new()
	bulb.name = "SceneLampBulb"
	var sm := SphereMesh.new()
	sm.radius = 0.068
	sm.height = 0.16
	sm.radial_segments = 12
	sm.rings = 8
	bulb.mesh = sm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = col.lightened(0.28)
	bmat.emission_enabled = true
	bmat.emission = col
	FlashGuard.set_emission(bmat, 1.0, 2.2)
	bmat.roughness = 0.6
	bmat.roughness_texture = BULB_ROUGH
	bmat.normal_enabled = true
	bmat.normal_texture = BULB_NORMAL
	bulb.material_override = bmat
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulb.position = pos
	bulb.visibility_range_end = 140.0
	holder.add_child(bulb)
	if _lamp_pool == null or not is_instance_valid(_lamp_pool):
		_lamp_pool = Node3D.new()
		_lamp_pool.name = "SceneLampPool"
		_lamps.clear()
		pool_parent.add_child(_lamp_pool)
	var light: OmniLight3D = null
	for cand in _lamps:
		if is_instance_valid(cand) and not cand.has_meta("lit_by_bulb"):
			light = cand
			break
	if light == null:
		light = OmniLight3D.new()
		light.shadow_enabled = false
		light.omni_attenuation = 1.5
		light.distance_fade_enabled = true
		light.distance_fade_begin = 60.0
		light.distance_fade_length = 20.0
		_lamp_pool.add_child(light)
		_lamps.append(light)
	light.name = "SceneLampLight_" + String(holder.get_meta("scene_id", ""))
	light.light_color = col
	light.light_energy = float(spec.get("energy", 1.8))
	light.omni_range = float(spec.get("range", 10.5))
	light.visible = false
	light.set_meta("lit_by_bulb", true)
	bulb.tree_entered.connect(_follow.bind(light, bulb))
	bulb.visibility_changed.connect(_follow.bind(light, bulb))
	bulb.tree_exiting.connect(_let_go.bind(light))


# A light burns only where its bulb is seen.
static func _follow(light: OmniLight3D, bulb: Node3D) -> void:
	light.visible = light.has_meta("lit_by_bulb") and bulb.is_visible_in_tree()
	if light.visible:
		light.global_position = bulb.global_position + Vector3.DOWN * 0.06


# The light stays, dark, for the next park that has a lamp.
static func _let_go(light: OmniLight3D) -> void:
	light.visible = false
	light.remove_meta("lit_by_bulb")


static func _load_packed(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path]
	if not ResourceLoader.exists(path):
		_scene_cache[path] = null
		return null
	var packed := load(path) as PackedScene
	_scene_cache[path] = packed
	return packed


static func _dress_instance(root: Node, lod: int) -> void:
	var r: Array = LOD_RANGES[clampi(lod, 0, 2)]
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.visibility_range_begin = float(r[0])
		view.visibility_range_end = float(r[1])
		view.visibility_range_begin_margin = float(r[2])
		view.visibility_range_end_margin = float(r[3])
		view.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		if view.mesh == null:
			continue
		for si in view.mesh.get_surface_count():
			var orig := view.mesh.surface_get_material(si)
			var slot := String(orig.resource_name) if orig != null else ""
			var mat := _pbr_material(slot)
			if mat != null:
				view.set_surface_override_material(si, mat)


static func _pbr_material(slot: String) -> StandardMaterial3D:
	if _mat_cache.has(slot):
		return _mat_cache[slot]
	if slot != ATLAS_SLOT:
		return null
	var mat := StandardMaterial3D.new()
	mat.resource_name = slot
	mat.albedo_color = Color(ALBEDO_SCALE, ALBEDO_SCALE, ALBEDO_SCALE)
	mat.albedo_texture = load(ATLAS % "albedo")
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.normal_enabled = true
	mat.normal_texture = load(ATLAS % "normal")
	mat.normal_scale = 0.72
	var orm: Texture2D = load(ATLAS % "orm")
	mat.roughness = 1.0
	mat.roughness_texture = orm
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.metallic = 1.0
	mat.metallic_texture = orm
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	# Edge-on faces would otherwise drop to a mip where the atlas's bands run together.
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# The cloth was drawn from both sides.
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cache[slot] = mat
	return mat
