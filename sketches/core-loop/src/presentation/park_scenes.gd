extends RefCounted

# Loads real-size storytelling scenes declared under "scenes" in src/world/park/props/park_<name>.json.
# Each scene preserves its Hit_<what> pivot child (origin on real hinge, local X axis) so touch/physics
# code can swing, roll, spin, or snap it without rebuilding meshes, and binds named PBR material slots
# directly to origin/t3/look-materials tiles.

const PBR_SLOTS := {
	"w1_timber": ["w1_timber", 0.88, 0.0, 1.0],
	"w1_timber_beam": ["w1_timber_beam", 0.90, 0.0, 1.0],
	"w1_teal_paint": ["w1_teal_paint", 0.68, 0.16, 1.0],
	"w1_signal_orange": ["w1_signal_orange", 0.60, 0.08, 1.0],
	"nb3_w1_sluice_iron": ["nb3_w1_sluice_iron", 0.72, 0.76, 1.0],
	"nb3_rusted_salvaged_plate_worn": ["nb3_rusted_salvaged_plate_worn", 0.76, 0.72, 1.0],
	"w1_concrete": ["w1_concrete", 0.92, 0.0, 1.0],
	"w1_mooring_rope": ["w1_mooring_rope", 0.94, 0.0, 1.0],
	"nb3_w3_sailcloth_canopy": ["nb3_w3_sailcloth_canopy", 0.92, 0.0, 1.0],
	"w3_cast_bronze": ["w3_cast_bronze", 0.42, 0.88, 1.0],
	"w1_window_glass": ["w1_window_glass", 0.22, 0.12, 1.0],
	"nb3_w1_soot": ["nb3_w1_soot", 0.96, 0.0, 1.0],
}

const LOD_RANGES := [
	[0.0, 40.0, 0.0, 6.0],
	[40.0, 95.0, 6.0, 8.0],
	[95.0, 260.0, 8.0, 16.0],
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
	var stem := String(spec[0])
	var mat := StandardMaterial3D.new()
	mat.resource_name = slot
	mat.roughness = float(spec[1])
	mat.metallic = float(spec[2])
	var alb := "res://assets/textures/pbr/%s_albedo.png" % stem
	var nrm := "res://assets/textures/pbr/%s_normal.png" % stem
	var rgh := "res://assets/textures/pbr/%s_roughness.png" % stem
	if ResourceLoader.exists(alb):
		mat.albedo_texture = load(alb)
	if ResourceLoader.exists(nrm):
		mat.normal_enabled = true
		mat.normal_texture = load(nrm)
	if ResourceLoader.exists(rgh):
		mat.roughness_texture = load(rgh)
	_mat_cache[slot] = mat
	return mat
