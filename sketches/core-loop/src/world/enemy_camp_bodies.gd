extends RefCounted

const Palette := preload("res://src/core/palette.gd")

const GLB_FLY_NODES := ["Part_1", "Part_2", "Part_3", "Part_4", "Part_5"]
const LAMP_LIT_COLOR := Color("f5bd5c")
const LAMP_DARK_COLOR := Color("2e2a24")

const DEFAULT_SPEC := {
	"model": "",
	"remains_model": "",
	"size": Vector3(5.6, 4.8, 4.8),
	"door": Vector3(0.0, 0.2, 3.4),
	"door_dir": Vector3(0.0, 0.0, 1.0),
	"door_axis": "y",
	"smoke": Vector3(0.0, 4.8, 0.0),
	"tier": 3,
	"shape": "generic_depot",
	"color_body": Palette.VERDIGRIS,
	"color_trim": Palette.RUST,
	"color_accent": Palette.AMBER,
	"remains_height": 1.4,
}

const SPECS := {
	"chaser": {
		"model": "res://assets/models/world_one/camp_chaser.glb",
		"remains_model": "res://assets/models/world_one/camp_chaser_remains.glb",
		"size": Vector3(5.2, 4.85, 7.2),
		"door": Vector3(0.0, 0.2, 4.8),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"door_axis": "y",
		"smoke": Vector3(1.1, 4.85, -2.2),
		"tier": 2,
		"shape": "pig_launcher",
		"color_body": Palette.VERDIGRIS,
		"color_trim": Palette.RUST,
		"color_accent": Palette.BRASS,
		"remains_height": 1.12,
	},
	"lobber": {
		"model": "res://assets/models/world_one/camp_lobber.glb",
		"remains_model": "res://assets/models/world_one/camp_lobber_remains.glb",
		"size": Vector3(5.96, 5.8, 5.96),
		"door": Vector3(0.0, 0.2, 3.9),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"door_axis": "y",
		"smoke": Vector3(0.0, 5.8, 2.0),
		"tier": 3,
		"shape": "bung_mortar",
		"color_body": Palette.SLATE,
		"color_trim": Palette.RUST,
		"color_accent": Palette.HAZARD,
		"remains_height": 1.47,
	},
	"mag_trapper": {
		"model": "res://assets/models/world_one/camp_mag_trapper.glb",
		"remains_model": "res://assets/models/world_one/camp_mag_trapper_remains.glb",
		"size": Vector3(6.06, 5.15, 2.95),
		"door": Vector3(0.0, 0.2, 2.5),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"door_axis": "x",
		"smoke": Vector3(0.0, 5.15, 0.0),
		"tier": 3,
		"shape": "crane_magnet",
		"color_body": Palette.VERDIGRIS,
		"color_trim": Palette.CHARCOAL,
		"color_accent": Palette.HAZARD,
		"remains_height": 1.27,
	},
	"plated_brute": {
		"model": "res://assets/models/world_one/camp_plated_brute.glb",
		"remains_model": "res://assets/models/world_one/camp_plated_brute_remains.glb",
		"size": Vector3(7.32, 6.2, 4.2),
		"door": Vector3(0.0, 0.2, 3.3),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"door_axis": "x",
		"smoke": Vector3(0.0, 6.2, 0.0),
		"tier": 4,
		"shape": "stoplog_gantry",
		"color_body": Palette.SLATE,
		"color_trim": Palette.VERDIGRIS,
		"color_accent": Palette.RUST,
		"remains_height": 1.82,
	},
	"winch_drone": {
		"model": "res://assets/models/world_one/camp_winch_drone.glb",
		"remains_model": "res://assets/models/world_one/camp_winch_drone_remains.glb",
		"size": Vector3(4.6, 9.2, 4.6),
		"door": Vector3(0.0, 0.2, 3.4),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"door_axis": "x",
		"smoke": Vector3(0.0, 9.2, -0.1),
		"tier": 3,
		"shape": "winch_mast",
		"color_body": Palette.RUST,
		"color_trim": Palette.CHARCOAL,
		"color_accent": Palette.BRASS,
		"remains_height": 1.95,
	},
	"hooker": {
		"model": "res://assets/models/world_one/camp_hooker.glb",
		"remains_model": "res://assets/models/world_one/camp_hooker_remains.glb",
		"size": Vector3(5.8, 4.95, 5.8),
		"door": Vector3(0.0, 0.2, 3.8),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"door_axis": "y",
		"smoke": Vector3(0.0, 4.95, -0.2),
		"tier": 2,
		"shape": "mooring_capstan",
		"color_body": Palette.COPPER,
		"color_trim": Palette.CHARCOAL,
		"color_accent": Palette.BRASS,
		"remains_height": 1.28,
	},
}

const CONCRETE_COLOR := Color("8b8274")
const CAVITY_COLOR := Color("20221f")

const GLB_FLY_SPECS := [
	{"node": "Part_1", "fwd": 1.05, "lift": 4.4, "side": -1.6, "spin": Vector3(3.2, 2.4, 1.6), "roll": true},
	{"node": "Part_2", "fwd": 0.90, "lift": 3.8, "side": 1.8, "spin": Vector3(2.8, -1.9, 2.2), "roll": true},
	{"node": "Part_3", "fwd": 0.85, "lift": 5.6, "side": -2.4, "spin": Vector3(4.2, 3.0, 2.4), "roll": false},
	{"node": "Part_4", "fwd": 0.78, "lift": 4.8, "side": 2.6, "spin": Vector3(3.6, 2.8, -3.4), "roll": false},
	{"node": "Part_5", "fwd": 0.72, "lift": 5.2, "side": 0.9, "spin": Vector3(4.0, -3.2, 2.0), "roll": false},
]

const DEFAULT_FLY_SPECS := [
	{"node": "Roof", "pivot": Vector3(0.0, 3.8, 0.0), "fwd": 0.85, "lift": 5.0, "side": 0.6, "spin": Vector3(2.8, 1.4, 1.6), "roll": false},
	{"node": "Hull", "pivot": Vector3(0.0, 1.9, 0.0), "fwd": 0.65, "lift": 3.4, "side": -0.8, "spin": Vector3(1.8, 2.0, 1.2), "roll": false},
]

static var _mat_cache := {}
static var _scene_cache := {}
static var _tex_cached: Texture2D = null


static func reset_for_tests() -> void:
	_mat_cache.clear()
	_scene_cache.clear()
	_tex_cached = null


static func _reset() -> void:
	reset_for_tests()


static func spec_for(enemy_kind: String) -> Dictionary:
	return (SPECS.get(enemy_kind, DEFAULT_SPEC) as Dictionary).duplicate()


static func is_glb_kind(enemy_kind: String) -> bool:
	var model_path := String(spec_for(enemy_kind).get("model", ""))
	return model_path != "" and ResourceLoader.exists(model_path)


static func fly_parts_for(enemy_kind: String) -> Array:
	if is_glb_kind(enemy_kind):
		return GLB_FLY_SPECS.duplicate(true)
	return DEFAULT_FLY_SPECS.duplicate(true)


static func artist_table() -> Array:
	var out: Array = []
	for kind in ["chaser", "lobber", "mag_trapper", "plated_brute", "winch_drone", "hooker"]:
		var s := spec_for(kind)
		out.append({
			"enemy": kind,
			"shape": s["shape"],
			"model": s["model"],
			"remains_model": s["remains_model"],
			"size": s["size"],
			"door": s["door"],
			"door_axis": s["door_axis"],
			"smoke": s["smoke"],
			"fly_parts": fly_parts_for(kind),
		})
	return out


static func size_for(enemy_kind: String) -> Vector3:
	return spec_for(enemy_kind)["size"] as Vector3


static func tier_for(enemy_kind: String) -> int:
	return int(spec_for(enemy_kind)["tier"])


static func door_local(enemy_kind: String) -> Vector3:
	return spec_for(enemy_kind)["door"] as Vector3


static func door_axis_for(enemy_kind: String) -> String:
	return String(spec_for(enemy_kind).get("door_axis", "y"))


static func door_world(enemy_kind: String, post_at: Vector3, yaw_deg: float) -> Vector3:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	return post_at + basis * door_local(enemy_kind)


static func door_forward(enemy_kind: String, yaw_deg: float) -> Vector3:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	return (basis * (spec_for(enemy_kind)["door_dir"] as Vector3)).normalized()


static func smoke_local(enemy_kind: String) -> Vector3:
	return spec_for(enemy_kind).get("smoke", Vector3(0.0, size_for(enemy_kind).y, 0.0)) as Vector3


static func smoke_world(enemy_kind: String, post_at: Vector3, yaw_deg: float) -> Vector3:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	return post_at + basis * smoke_local(enemy_kind)


static func remains_height(enemy_kind: String) -> float:
	return float(spec_for(enemy_kind).get("remains_height", 1.4))


static func make_piece_row(piece_id: String, enemy_kind: String, ground_pos: Vector3, yaw_deg: float,
		hp: float, break_by: String, scrap_reward: int, draw_visuals: bool, callbacks: Dictionary = {}) -> Dictionary:
	var size := size_for(enemy_kind)
	var centre := Vector3(ground_pos.x, ground_pos.y + size.y * 0.5, ground_pos.z)
	var visual: Node3D = build_visual(enemy_kind, true) if draw_visuals else null
	var remains: Node3D = build_remains(enemy_kind) if draw_visuals else null
	var on_hit_cb: Callable = callbacks.get("on_hit_fx", Callable())
	return {
		"id": piece_id,
		"kind": "enemy_camp",
		"tier": tier_for(enemy_kind),
		"at": centre,
		"size": size,
		"yaw_deg": yaw_deg,
		"hp": maxf(1.0, hp),
		"break_by": break_by,
		"scrap_reward": scrap_reward,
		"door_axis": door_axis_for(enemy_kind),
		"visual": visual,
		"remains": remains,
		"fly_parts": fly_parts_for(enemy_kind),
		"on_break": callbacks.get("on_break", Callable()),
		"on_bounce": callbacks.get("on_bounce", Callable()),
		"on_pass": callbacks.get("on_pass", Callable()),
		"on_hit_fx": func(id: String, hp_ratio: float, at: Vector3) -> void:
			if visual != null and is_instance_valid(visual):
				apply_damage_look(visual, hp_ratio)
			if on_hit_cb.is_valid():
				on_hit_cb.call(id, hp_ratio, at),
	}


static func _load_scene(path: String) -> PackedScene:
	if _scene_cache.has(path):
		return _scene_cache[path] as PackedScene
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed != null:
		_scene_cache[path] = packed
	return packed


static func build_visual(enemy_kind: String, unique_materials := true) -> Node3D:
	var spec := spec_for(enemy_kind)
	var size: Vector3 = spec["size"]
	var root := Node3D.new()
	root.name = "CampBody_" + enemy_kind
	var model_path := String(spec.get("model", ""))
	var packed := _load_scene(model_path) if model_path != "" else null
	if packed != null:
		var inst := packed.instantiate()
		if inst is Node3D:
			var model_root := inst as Node3D
			model_root.name = "Model"
			# GLB origin is already on the ground with +Z front; offset by -size.y * 0.5 inside wrapper centred at box mid.
			model_root.position = Vector3(0.0, -size.y * 0.5, 0.0)
			root.add_child(model_root)
			if unique_materials:
				_clone_mesh_materials(model_root)
			set_lamp_lit(root, true)
			var door := model_root.find_child("Door", true, false) as Node3D
			if door != null:
				door.rotation = Vector3.ZERO
			return root
	# Fallback plain-shape depot for Worlds 2 and 3 (until their GLBs ship).
	var body_root := Node3D.new()
	body_root.name = "Body"
	body_root.position = Vector3(0.0, -size.y * 0.5, 0.0)
	root.add_child(body_root)
	var mats := _palette_mats(spec, unique_materials)
	_build_generic_depot(body_root, size, mats)
	return root


static func build_remains(enemy_kind: String) -> Node3D:
	var spec := spec_for(enemy_kind)
	var size: Vector3 = spec["size"]
	var root := Node3D.new()
	root.name = "CampRemains_" + enemy_kind
	var rem_path := String(spec.get("remains_model", ""))
	var packed := _load_scene(rem_path) if rem_path != "" else null
	if packed != null:
		var inst := packed.instantiate()
		if inst is Node3D:
			var model_root := inst as Node3D
			model_root.name = "Remains"
			model_root.position = Vector3(0.0, -size.y * 0.5, 0.0)
			root.add_child(model_root)
			return root
	# Fallback remains for Worlds 2 and 3 generic depot.
	var body_root := Node3D.new()
	body_root.name = "Remains"
	body_root.position = Vector3(0.0, -size.y * 0.5, 0.0)
	root.add_child(body_root)
	var mats := _palette_mats(spec, false)
	_box(body_root, "Base", Vector3(size.x * 0.9, 0.45, size.z * 0.9), Vector3(0.0, 0.225, 0.0), mats["concrete"])
	_box(body_root, "Stump", Vector3(size.x * 0.55, 1.0, size.z * 0.45), Vector3(-0.3, 0.65, -0.2), mats["body"], Vector3(0.18, 0.22, -0.14))
	return root


static func set_lamp_lit(visual_root: Node3D, lit: bool) -> void:
	if not is_instance_valid(visual_root):
		return
	var lamp := visual_root.find_child("Lamp", true, false)
	if lamp == null:
		return
	var meshes: Array = [lamp] if lamp is MeshInstance3D else lamp.find_children("*", "MeshInstance3D", true, false)
	for node in meshes:
		var mi := node as MeshInstance3D
		var mat: StandardMaterial3D = null
		if mi.material_override is StandardMaterial3D:
			mat = mi.material_override as StandardMaterial3D
		elif mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var surf_mat := mi.get_active_material(0)
			if surf_mat is StandardMaterial3D:
				mat = (surf_mat as StandardMaterial3D).duplicate()
				mi.material_override = mat
		if mat == null:
			mat = StandardMaterial3D.new()
			mi.material_override = mat
		mat.set_meta("camp_lamp", true)
		if lit:
			mat.albedo_color = LAMP_LIT_COLOR
			mat.emission_enabled = true
			mat.emission = LAMP_LIT_COLOR
			mat.emission_energy_multiplier = 0.98
		else:
			mat.albedo_color = LAMP_DARK_COLOR
			mat.emission_enabled = false
			mat.emission_energy_multiplier = 0.0


static func lamp_is_lit(visual_root: Node3D) -> bool:
	if not is_instance_valid(visual_root):
		return false
	var lamp := visual_root.find_child("Lamp", true, false)
	if lamp == null:
		return false
	var mi := lamp as MeshInstance3D
	if mi == null:
		var found := lamp.find_children("*", "MeshInstance3D", true, false)
		mi = found[0] as MeshInstance3D if not found.is_empty() else null
	if mi == null:
		return false
	var mat := mi.material_override as StandardMaterial3D
	if mat == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
		mat = mi.get_active_material(0) as StandardMaterial3D
	return mat != null and mat.emission_enabled


static func apply_damage_look(visual_root: Node3D, hp_ratio: float) -> void:
	if not is_instance_valid(visual_root):
		return
	var ratio := clampf(hp_ratio, 0.0, 1.0)
	var wear := 1.0 - ratio
	var body := visual_root.get_node_or_null("Model") as Node3D
	if body == null:
		body = visual_root.get_node_or_null("Body") as Node3D
	if body != null:
		body.rotation = Vector3(wear * 0.06, wear * 0.03, wear * 0.08)
	for node in visual_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var mat := mi.material_override as StandardMaterial3D
		if mat == null or mat.has_meta("camp_glow") or mat.has_meta("camp_lamp"):
			continue
		if not mat.has_meta("camp_base_color"):
			mat.set_meta("camp_base_color", mat.albedo_color)
		var base: Color = mat.get_meta("camp_base_color")
		mat.albedo_color = base.darkened(wear * 0.38).lerp(Palette.CHARCOAL, wear * 0.18)


static func _clone_mesh_materials(root: Node3D) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			if mat is StandardMaterial3D:
				var copy := (mat as StandardMaterial3D).duplicate()
				mi.set_surface_override_material(s, copy)


static func _palette_mats(spec: Dictionary, unique: bool) -> Dictionary:
	var body_c := (spec["color_body"] as Color).lightened(0.20)
	var trim_raw := spec["color_trim"] as Color
	var trim_c := trim_raw.lightened(0.24) if trim_raw != Palette.CHARCOAL else Color("4a5654")
	var accent_c := (spec["color_accent"] as Color).lightened(0.12)
	return {
		"body": _make_mat(body_c, 0.82, 0.18, unique),
		"trim": _make_mat(trim_c, 0.86, 0.16, unique),
		"accent": _make_mat(accent_c, 0.64, 0.26, unique),
		"concrete": _make_mat(CONCRETE_COLOR.lightened(0.08), 0.92, 0.0, unique),
		"dark": _make_mat(CAVITY_COLOR.lightened(0.06), 0.95, 0.06, unique),
		"glow": _make_glow_mat(LAMP_LIT_COLOR),
	}


static func _make_mat(color: Color, roughness: float, metallic: float, unique: bool) -> StandardMaterial3D:
	if _tex_cached == null:
		_tex_cached = Palette.painted_texture()
	if not unique:
		var key := "%s:%.2f:%.2f" % [color.to_html(false), roughness, metallic]
		if _mat_cache.has(key):
			return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.albedo_texture = _tex_cached
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / 2.4
	mat.roughness = roughness
	mat.metallic = metallic
	mat.set_meta("camp_base_color", color)
	if not unique:
		var key := "%s:%.2f:%.2f" % [color.to_html(false), roughness, metallic]
		_mat_cache[key] = mat
	return mat


static func _make_glow_mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.98
	mat.roughness = 0.35
	mat.set_meta("camp_glow", true)
	return mat


static func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _build_generic_depot(root: Node3D, size: Vector3, m: Dictionary) -> void:
	_box(root, "Pad", Vector3(size.x, 0.5, size.z), Vector3(0.0, 0.25, 0.0), m["concrete"])
	_box(root, "Hull", Vector3(size.x * 0.82, size.y * 0.72, size.z * 0.78), Vector3(0.0, size.y * 0.4, 0.0), m["body"])
	_box(root, "Roof", Vector3(size.x * 0.9, 0.48, size.z * 0.86), Vector3(0.0, size.y * 0.79, 0.0), m["trim"])
	_box(root, "BayVoid", Vector3(size.x * 0.42, size.y * 0.42, 0.3), Vector3(0.0, size.y * 0.26, size.z * 0.39), m["dark"])
	_box(root, "BayGlow", Vector3(size.x * 0.26, size.y * 0.24, 0.12), Vector3(0.0, size.y * 0.24, size.z * 0.44), m["glow"])
