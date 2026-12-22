extends RefCounted

# Loads real-size storytelling scenes declared under "scenes" in src/world/park/props/park_<name>.json.
# Each scene preserves its Hit_<what> pivot child (origin on real hinge, local X axis) so touch/physics
# code can swing, roll, spin, or snap it without rebuilding meshes, and maps named material slots to
# clean, joint-free, real-scale PBR materials built from origin/t3/look-materials tiles.

# Slot -> [normal_rough_stem, albedo_stem ("" = solid tint), albedo_color, roughness, metallic, uv_scale, cull_disabled]
const PBR_SLOTS := {
	"scene_timber_long": ["w1_timber_beam", "w1_timber_beam", Color(0.95, 0.88, 0.78), 0.88, 0.0, Vector3(0.75, 0.75, 1.0), false],
	"scene_wood_sawn": ["w1_timber_beam", "w1_timber_beam", Color(1.48, 1.34, 1.06), 0.90, 0.0, Vector3(1.1, 1.1, 1.0), false],
	"scene_steel_pipe": ["nb3_w1_hot_steel", "nb3_w1_hot_steel", Color(0.46, 0.43, 0.41), 0.62, 0.78, Vector3(0.9, 0.9, 1.0), false],
	"scene_paint_teal": ["nb3_w1_hot_steel", "", Color(0.24, 0.41, 0.40), 0.68, 0.14, Vector3(0.8, 0.8, 1.0), false],
	"scene_red_lead": ["nb3_w1_hot_steel", "nb3_w1_hot_steel", Color(0.62, 0.36, 0.28), 0.82, 0.24, Vector3(1.1, 1.1, 1.0), false],
	"scene_canvas_cream": ["nb3_w3_sailcloth_canopy", "", Color(0.95, 0.92, 0.84), 0.94, 0.0, Vector3(0.65, 0.65, 1.0), true],
	"scene_canvas_blue": ["nb3_w3_sailcloth_canopy", "", Color(0.44, 0.56, 0.70), 0.94, 0.0, Vector3(0.65, 0.65, 1.0), true],
	"scene_brass": ["w3_cast_bronze", "w3_cast_bronze", Color(1.15, 0.96, 0.62), 0.40, 0.86, Vector3(1.4, 1.4, 1.0), false],
}

const LOD_RANGES := [
	[0.0, 48.0, 0.0, 6.0],
	[48.0, 110.0, 6.0, 8.0],
	[110.0, 280.0, 8.0, 16.0],
]

static var _mat_cache := {}
static var _scene_cache := {}


static func reset_cache() -> void:
	_mat_cache.clear()
	_scene_cache.clear()


static func attach_for_map(parent: Node3D, map_id: String, rows: Array, ground: Callable) -> Array[Node3D]:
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
		parent.add_child(holder)
		built.append(holder)
	return built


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
	if not PBR_SLOTS.has(slot):
		return null
	var spec: Array = PBR_SLOTS[slot]
	var nr_stem := String(spec[0])
	var alb_stem := String(spec[1])
	var mat := StandardMaterial3D.new()
	mat.resource_name = slot
	mat.albedo_color = spec[2]
	mat.roughness = float(spec[3])
	mat.metallic = float(spec[4])
	mat.uv1_scale = spec[5]
	if bool(spec[6]):
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not alb_stem.is_empty():
		var alb := "res://assets/textures/pbr/%s_albedo.png" % alb_stem
		if ResourceLoader.exists(alb):
			mat.albedo_texture = load(alb)
	var nrm := "res://assets/textures/pbr/%s_normal.png" % nr_stem
	var rgh := "res://assets/textures/pbr/%s_roughness.png" % nr_stem
	if ResourceLoader.exists(nrm):
		mat.normal_enabled = true
		mat.normal_texture = load(nrm)
		mat.normal_scale = 0.72
	if ResourceLoader.exists(rgh):
		mat.roughness_texture = load(rgh)
	_mat_cache[slot] = mat
	return mat
