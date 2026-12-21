extends RefCounted

const Palette := preload("res://src/core/palette.gd")

const DEFAULT_SPEC := {
	"model": "",
	"size": Vector3(5.6, 4.8, 4.8),
	"door": Vector3(0.0, 0.2, 3.4),
	"door_dir": Vector3(0.0, 0.0, 1.0),
	"tier": 3,
	"shape": "generic_depot",
	"color_body": Palette.VERDIGRIS,
	"color_trim": Palette.RUST,
	"color_accent": Palette.AMBER,
	"remains_height": 1.4,
}

const SPECS := {
	"chaser": {
		"model": "",
		"size": Vector3(5.4, 4.4, 7.6),
		"door": Vector3(0.0, 0.2, 4.8),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"tier": 2,
		"shape": "pig_launcher",
		"color_body": Palette.VERDIGRIS,
		"color_trim": Palette.RUST,
		"color_accent": Palette.BRASS,
		"remains_height": 1.3,
	},
	"lobber": {
		"model": "",
		"size": Vector3(5.6, 5.8, 5.6),
		"door": Vector3(0.0, 0.2, 3.9),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"tier": 3,
		"shape": "bung_mortar",
		"color_body": Palette.SLATE,
		"color_trim": Palette.RUST,
		"color_accent": Palette.HAZARD,
		"remains_height": 1.6,
	},
	"mag_trapper": {
		"model": "",
		"size": Vector3(6.0, 5.0, 3.0),
		"door": Vector3(0.0, 0.2, 2.5),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"tier": 3,
		"shape": "crane_magnet",
		"color_body": Palette.VERDIGRIS,
		"color_trim": Palette.CHARCOAL,
		"color_accent": Palette.HAZARD,
		"remains_height": 1.4,
	},
	"plated_brute": {
		"model": "",
		"size": Vector3(7.2, 6.2, 4.2),
		"door": Vector3(0.0, 0.2, 3.3),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"tier": 4,
		"shape": "stoplog_gantry",
		"color_body": Palette.SLATE,
		"color_trim": Palette.VERDIGRIS,
		"color_accent": Palette.RUST,
		"remains_height": 1.9,
	},
	"winch_drone": {
		"model": "",
		"size": Vector3(4.8, 9.2, 4.8),
		"door": Vector3(0.0, 0.2, 3.4),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"tier": 3,
		"shape": "winch_mast",
		"color_body": Palette.RUST,
		"color_trim": Palette.CHARCOAL,
		"color_accent": Palette.BRASS,
		"remains_height": 2.1,
	},
	"hooker": {
		"model": "",
		"size": Vector3(5.6, 4.8, 5.6),
		"door": Vector3(0.0, 0.2, 3.8),
		"door_dir": Vector3(0.0, 0.0, 1.0),
		"tier": 2,
		"shape": "mooring_capstan",
		"color_body": Palette.COPPER,
		"color_trim": Palette.CHARCOAL,
		"color_accent": Palette.BRASS,
		"remains_height": 1.3,
	},
}

const CONCRETE_COLOR := Color("8b8274")
const TIMBER_COLOR := Color("6e5238")
const CAVITY_COLOR := Color("1a1b19")

static var _mat_cache := {}
static var _tex_cached: Texture2D = null


static func reset_for_tests() -> void:
	_mat_cache.clear()
	_tex_cached = null


static func _reset() -> void:
	reset_for_tests()


static func spec_for(enemy_kind: String) -> Dictionary:
	return (SPECS.get(enemy_kind, DEFAULT_SPEC) as Dictionary).duplicate()


static func size_for(enemy_kind: String) -> Vector3:
	return spec_for(enemy_kind)["size"] as Vector3


static func tier_for(enemy_kind: String) -> int:
	return int(spec_for(enemy_kind)["tier"])


static func door_local(enemy_kind: String) -> Vector3:
	return spec_for(enemy_kind)["door"] as Vector3


static func door_world(enemy_kind: String, post_at: Vector3, yaw_deg: float) -> Vector3:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	return post_at + basis * door_local(enemy_kind)


static func door_forward(enemy_kind: String, yaw_deg: float) -> Vector3:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	return (basis * (spec_for(enemy_kind)["door_dir"] as Vector3)).normalized()


static func build_visual(enemy_kind: String, unique_materials := true) -> Node3D:
	var spec := spec_for(enemy_kind)
	var size: Vector3 = spec["size"]
	var root := Node3D.new()
	root.name = "CampBody_" + enemy_kind
	var model_path := String(spec.get("model", ""))
	if model_path != "" and ResourceLoader.exists(model_path):
		var packed := load(model_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			if inst is Node3D:
				(inst as Node3D).position = Vector3(0.0, -size.y * 0.5, 0.0)
				root.add_child(inst)
				return root
	var body_root := Node3D.new()
	body_root.name = "Body"
	body_root.position = Vector3(0.0, -size.y * 0.5, 0.0)
	root.add_child(body_root)
	var mats := _palette_mats(spec, unique_materials)
	match String(spec["shape"]):
		"pig_launcher":
			_build_pig_launcher(body_root, mats)
		"bung_mortar":
			_build_bung_mortar(body_root, mats)
		"crane_magnet":
			_build_crane_magnet(body_root, mats)
		"stoplog_gantry":
			_build_stoplog_gantry(body_root, mats)
		"winch_mast":
			_build_winch_mast(body_root, mats)
		"mooring_capstan":
			_build_mooring_capstan(body_root, mats)
		_:
			_build_generic_depot(body_root, size, mats)
	return root


static func build_remains(enemy_kind: String) -> Node3D:
	var spec := spec_for(enemy_kind)
	var size: Vector3 = spec["size"]
	var root := Node3D.new()
	root.name = "CampRemains_" + enemy_kind
	var body_root := Node3D.new()
	body_root.name = "Remains"
	body_root.position = Vector3(0.0, -size.y * 0.5, 0.0)
	root.add_child(body_root)
	var mats := _palette_mats(spec, false)
	var dark_body := _make_mat((spec["color_body"] as Color).darkened(0.18), 0.88, 0.16, false)
	var dark_trim := _make_mat((spec["color_trim"] as Color).darkened(0.20), 0.90, 0.14, false)
	var scorch := _make_mat(CAVITY_COLOR.lightened(0.14), 0.96, 0.06, false)
	mats["body"] = dark_body
	mats["trim"] = dark_trim
	mats["scorch"] = scorch
	match String(spec["shape"]):
		"pig_launcher":
			_remains_pig_launcher(body_root, mats)
		"bung_mortar":
			_remains_bung_mortar(body_root, mats)
		"crane_magnet":
			_remains_crane_magnet(body_root, mats)
		"stoplog_gantry":
			_remains_stoplog_gantry(body_root, mats)
		"winch_mast":
			_remains_winch_mast(body_root, mats)
		"mooring_capstan":
			_remains_mooring_capstan(body_root, mats)
		_:
			_box(body_root, "Base", Vector3(size.x * 0.9, 0.45, size.z * 0.9), Vector3(0.0, 0.225, 0.0), mats["concrete"])
			_box(body_root, "Stump", Vector3(size.x * 0.55, 1.0, size.z * 0.45), Vector3(-0.3, 0.65, -0.2), mats["body"], Vector3(0.18, 0.22, -0.14))
	return root


static func apply_damage_look(visual_root: Node3D, hp_ratio: float) -> void:
	if not is_instance_valid(visual_root):
		return
	var ratio := clampf(hp_ratio, 0.0, 1.0)
	var wear := 1.0 - ratio
	var body := visual_root.get_node_or_null("Body") as Node3D
	if body != null:
		body.rotation = Vector3(wear * 0.07, wear * 0.04, wear * 0.09)
	for node in visual_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var mat := mi.material_override as StandardMaterial3D
		if mat == null or mat.has_meta("camp_glow"):
			continue
		if not mat.has_meta("camp_base_color"):
			mat.set_meta("camp_base_color", mat.albedo_color)
		var base: Color = mat.get_meta("camp_base_color")
		mat.albedo_color = base.darkened(wear * 0.38).lerp(Palette.CHARCOAL, wear * 0.18)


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
		"timber": _make_mat(TIMBER_COLOR.lightened(0.14), 0.88, 0.0, unique),
		"brass": _make_mat(Palette.BRASS.lightened(0.1), 0.52, 0.36, unique),
		"dark": _make_mat(CAVITY_COLOR.lightened(0.06), 0.95, 0.06, unique),
		"glow": _make_glow_mat(Color("f5bd5c"), 0.98),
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


static func _make_glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var key := "glow:%s:%.2f" % [color.to_html(false), energy]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.95
	mat.roughness = 0.5
	mat.set_meta("camp_glow", true)
	_mat_cache[key] = mat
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


static func _cyl(parent: Node3D, node_name: String, top_r: float, bot_r: float, height: float, pos: Vector3, mat: Material, rot := Vector3.ZERO, sides := 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bot_r
	mesh.height = height
	mesh.radial_segments = sides
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _build_pig_launcher(root: Node3D, m: Dictionary) -> void:
	# Concrete pad & twin cradle saddles
	_box(root, "Pad", Vector3(5.2, 0.45, 7.2), Vector3(0.0, 0.225, 0.0), m["concrete"])
	for z_off in [-1.8, 1.4]:
		_box(root, "Cradle", Vector3(4.6, 1.4, 0.85), Vector3(0.0, 0.9, z_off), m["concrete"])
		_box(root, "CradleTimber", Vector3(4.0, 0.35, 1.0), Vector3(0.0, 1.72, z_off), m["timber"])
	# Fat horizontal launcher barrel along Z
	_cyl(root, "Barrel", 1.85, 1.85, 6.2, Vector3(0.0, 2.55, -0.2), m["body"], Vector3(PI * 0.5, 0.0, 0.0), 20)
	# Heavy reinforcing flange rings
	for z_band in [-3.15, -1.2, 0.9, 2.8]:
		_cyl(root, "Flange", 2.08, 2.08, 0.28, Vector3(0.0, 2.55, z_band), m["trim"], Vector3(PI * 0.5, 0.0, 0.0), 20)
	# Rear cap and top pressure dome + relief pipe
	_cyl(root, "RearCap", 1.65, 1.9, 0.75, Vector3(0.0, 2.55, -3.55), m["trim"], Vector3(PI * 0.5, 0.0, 0.0), 16)
	_cyl(root, "Dome", 0.55, 0.65, 0.9, Vector3(0.0, 4.35, -1.6), m["accent"], Vector3.ZERO, 12)
	_cyl(root, "Stack", 0.28, 0.32, 1.4, Vector3(1.1, 4.15, -2.2), m["trim"], Vector3.ZERO, 10)
	# Dark launch bore cavity at front (+Z) with warm interior glint
	_cyl(root, "Bore", 1.62, 1.62, 0.2, Vector3(0.0, 2.55, 2.88), m["dark"], Vector3(PI * 0.5, 0.0, 0.0), 16)
	_cyl(root, "GlowRim", 0.95, 0.95, 0.14, Vector3(0.0, 2.55, 2.84), m["glow"], Vector3(PI * 0.5, 0.0, 0.0), 14)
	# Round hinged door swung slightly ajar on the left (-X) hinge
	var hinge := Node3D.new()
	hinge.name = "Hinge"
	hinge.position = Vector3(-1.92, 2.55, 2.95)
	hinge.rotation.y = -0.92
	root.add_child(hinge)
	_cyl(hinge, "Door", 1.72, 1.72, 0.3, Vector3(1.75, 0.0, 0.12), m["accent"], Vector3(PI * 0.5, 0.0, 0.0), 18)
	_cyl(hinge, "DoorRing", 1.85, 1.85, 0.12, Vector3(1.75, 0.0, 0.22), m["trim"], Vector3(PI * 0.5, 0.0, 0.0), 18)
	_box(hinge, "Latch", Vector3(0.85, 0.28, 0.28), Vector3(2.9, 0.0, 0.28), m["brass"])
	_box(root, "HingeBracket", Vector3(0.42, 1.2, 0.55), Vector3(-1.95, 2.55, 2.85), m["brass"])


static func _remains_pig_launcher(root: Node3D, m: Dictionary) -> void:
	_box(root, "Pad", Vector3(5.2, 0.45, 7.2), Vector3(0.0, 0.225, 0.0), m["concrete"])
	_box(root, "CradleA", Vector3(4.4, 0.95, 0.8), Vector3(0.0, 0.65, -1.8), m["concrete"], Vector3(0.0, 0.08, 0.04))
	_box(root, "CradleB", Vector3(3.8, 0.65, 0.75), Vector3(-0.3, 0.52, 1.4), m["concrete"], Vector3(0.05, -0.18, -0.08))
	_cyl(root, "BrokenBarrel", 1.8, 1.85, 2.2, Vector3(0.15, 1.15, -1.4), m["body"], Vector3(PI * 0.5 + 0.18, 0.12, 0.08), 16)
	_cyl(root, "FallenDoor", 1.65, 1.65, 0.28, Vector3(-1.6, 0.48, 2.4), m["trim"], Vector3(0.24, 0.55, 1.28), 16)
	_box(root, "Scorch", Vector3(3.2, 0.12, 4.2), Vector3(0.0, 0.46, 0.3), m["scorch"])


static func _build_bung_mortar(root: Node3D, m: Dictionary) -> void:
	# Stepped octagonal concrete apron + squat hopper tub
	_cyl(root, "Pad", 2.95, 3.15, 0.5, Vector3(0.0, 0.25, 0.0), m["concrete"], Vector3.ZERO, 8)
	_cyl(root, "Hopper", 2.15, 2.45, 2.15, Vector3(0.0, 1.5, -0.15), m["body"], Vector3.ZERO, 10)
	_cyl(root, "HopperRim", 2.4, 2.4, 0.32, Vector3(0.0, 2.55, -0.15), m["trim"], Vector3.ZERO, 10)
	# Heavy angled mortar tube rising forward & upward
	_cyl(root, "MortarTube", 1.15, 1.38, 4.8, Vector3(0.0, 3.85, 0.65), m["trim"], Vector3(0.58, 0.0, 0.0), 16)
	_cyl(root, "MuzzleCollar", 1.48, 1.32, 0.45, Vector3(0.0, 5.55, 1.85), m["accent"], Vector3(0.58, 0.0, 0.0), 16)
	_cyl(root, "MuzzleBore", 0.92, 0.92, 0.2, Vector3(0.0, 5.72, 1.98), m["dark"], Vector3(0.58, 0.0, 0.0), 14)
	# Front breech door framed in brass
	_box(root, "DoorFrame", Vector3(2.2, 1.9, 0.45), Vector3(0.0, 1.3, 2.18), m["brass"])
	_box(root, "DoorCavity", Vector3(1.55, 1.45, 0.25), Vector3(0.0, 1.25, 2.32), m["dark"])
	_box(root, "DoorGlow", Vector3(0.95, 0.75, 0.1), Vector3(0.0, 1.15, 2.38), m["glow"])
	# Timber rack of bung shells on side
	_box(root, "Rack", Vector3(1.2, 0.25, 2.2), Vector3(2.3, 0.62, 0.0), m["timber"])
	for z_off in [-0.6, 0.1, 0.8]:
		_cyl(root, "Shell", 0.36, 0.42, 0.95, Vector3(2.3, 1.12, z_off), m["accent"], Vector3(0.0, 0.0, 0.15), 10)


static func _remains_bung_mortar(root: Node3D, m: Dictionary) -> void:
	_cyl(root, "Pad", 2.95, 3.15, 0.5, Vector3(0.0, 0.25, 0.0), m["concrete"], Vector3.ZERO, 8)
	_cyl(root, "CrackedTub", 2.1, 2.35, 1.05, Vector3(0.0, 0.95, -0.15), m["body"], Vector3(0.08, 0.0, -0.05), 10)
	_cyl(root, "TubeStump", 1.18, 1.35, 1.9, Vector3(0.2, 1.65, 0.55), m["trim"], Vector3(1.05, 0.35, 0.22), 14)
	_cyl(root, "FallenRing", 1.42, 1.32, 0.42, Vector3(-1.85, 0.72, 1.9), m["trim"], Vector3(1.42, 0.2, 0.6), 14)
	_cyl(root, "Scorch", 2.1, 2.1, 0.1, Vector3(0.0, 0.52, 0.1), m["scorch"], Vector3.ZERO, 10)


static func _build_crane_magnet(root: Node3D, m: Dictionary) -> void:
	# 6 x 5 x 3 m braced crane-magnet frame
	for sx: float in [-1.0, 1.0]:
		var x := sx * 2.45
		_box(root, "Foot", Vector3(1.25, 0.55, 2.95), Vector3(x, 0.275, 0.0), m["concrete"])
		_box(root, "LegFront", Vector3(0.55, 4.4, 0.55), Vector3(x, 2.65, 0.85), m["body"], Vector3(-0.1, 0.0, 0.0))
		_box(root, "LegBack", Vector3(0.55, 4.4, 0.55), Vector3(x, 2.65, -0.85), m["body"], Vector3(0.1, 0.0, 0.0))
		_box(root, "SideBrace", Vector3(0.32, 0.32, 1.8), Vector3(x, 2.35, 0.0), m["trim"])
		_box(root, "DiagBrace", Vector3(0.26, 2.25, 0.26), Vector3(x, 3.3, 0.0), m["trim"], Vector3(0.62, 0.0, 0.0))
	# Heavy overhead cross-girder box beam at Y = 4.6 m
	_box(root, "CrossBeam", Vector3(6.0, 0.82, 1.7), Vector3(0.0, 4.59, 0.0), m["body"])
	_box(root, "BeamCap", Vector3(5.6, 0.24, 1.9), Vector3(0.0, 4.92, 0.0), m["brass"])
	_box(root, "WinchBox", Vector3(1.4, 0.55, 1.25), Vector3(0.0, 5.15, -0.15), m["trim"])
	# Twin hanging chains & huge round crane-magnet disc
	for sx in [-0.65, 0.65]:
		_cyl(root, "Chain", 0.09, 0.09, 1.75, Vector3(sx, 3.35, 0.0), m["brass"], Vector3.ZERO, 8)
	_cyl(root, "MagnetDisc", 1.65, 1.65, 0.58, Vector3(0.0, 2.35, 0.0), m["trim"], Vector3.ZERO, 20)
	_cyl(root, "MagnetBand", 1.72, 1.72, 0.22, Vector3(0.0, 2.38, 0.0), m["accent"], Vector3.ZERO, 20)
	_cyl(root, "MagnetGlow", 1.05, 1.05, 0.14, Vector3(0.0, 2.02, 0.0), m["glow"], Vector3.ZERO, 16)
	# Rear service door bay between legs
	_box(root, "DeployPad", Vector3(3.6, 0.3, 2.6), Vector3(0.0, 0.15, 0.0), m["concrete"])
	_box(root, "DoorPanel", Vector3(2.1, 1.55, 0.35), Vector3(0.0, 0.95, 0.95), m["dark"])
	_box(root, "DoorFrame", Vector3(2.4, 0.24, 0.45), Vector3(0.0, 1.78, 0.98), m["brass"])


static func _remains_crane_magnet(root: Node3D, m: Dictionary) -> void:
	for sx: float in [-1.0, 1.0]:
		var x := sx * 2.45
		_box(root, "Foot", Vector3(1.25, 0.55, 2.95), Vector3(x, 0.275, 0.0), m["concrete"])
		_box(root, "Stub", Vector3(0.55, 1.65, 0.65), Vector3(x, 1.25, 0.1), m["body"], Vector3(0.14 * sx, 0.1, -0.26 * sx))
	_cyl(root, "FallenMagnet", 1.65, 1.65, 0.56, Vector3(0.35, 0.58, 0.45), m["trim"], Vector3(0.28, 0.4, -0.2), 18)
	_box(root, "FallenBeam", Vector3(3.8, 0.62, 1.15), Vector3(-0.6, 0.68, -0.7), m["body"], Vector3(0.18, 0.32, -0.22))
	_box(root, "Scorch", Vector3(4.2, 0.1, 2.5), Vector3(0.0, 0.08, 0.0), m["scorch"])


static func _build_stoplog_gantry(root: Node3D, m: Dictionary) -> void:
	# Fortress concrete piers + overhanging cross-beam header
	_box(root, "Apron", Vector3(7.4, 0.45, 4.4), Vector3(0.0, 0.225, 0.0), m["concrete"])
	for sx in [-1.0, 1.0]:
		_box(root, "Pier", Vector3(1.55, 5.4, 3.4), Vector3(sx * 2.85, 3.05, 0.0), m["concrete"])
		_box(root, "GuideRail", Vector3(0.36, 4.8, 0.72), Vector3(sx * 2.02, 2.85, 0.25), m["trim"])
		_box(root, "HoistCap", Vector3(1.25, 0.75, 1.6), Vector3(sx * 2.75, 6.1, 0.0), m["brass"])
	_box(root, "Header", Vector3(7.3, 1.05, 3.7), Vector3(0.0, 5.38, 0.0), m["body"])
	_box(root, "HeaderTrim", Vector3(7.5, 0.24, 3.85), Vector3(0.0, 5.82, 0.0), m["accent"])
	# Three thick stacked steel stoplog plates with bottom gate slightly lifted
	for i in 3:
		var y := 1.95 + float(i) * 1.15
		_box(root, "Stoplog_%d" % i, Vector3(4.15, 0.92, 0.85), Vector3(0.0, y, 0.35), m["trim"] if i % 2 == 0 else m["body"])
		_box(root, "PlateBand_%d" % i, Vector3(4.25, 0.16, 0.92), Vector3(0.0, y, 0.38), m["accent"])
	# Open bay cavity underneath the raised bottom stoplog
	_box(root, "DoorCavity", Vector3(3.8, 1.35, 1.4), Vector3(0.0, 1.1, -0.25), m["dark"])
	_box(root, "DoorGlow", Vector3(2.4, 0.75, 0.2), Vector3(0.0, 0.95, 0.12), m["glow"])


static func _remains_stoplog_gantry(root: Node3D, m: Dictionary) -> void:
	_box(root, "Apron", Vector3(7.4, 0.45, 4.4), Vector3(0.0, 0.225, 0.0), m["concrete"])
	_box(root, "PierL", Vector3(1.55, 2.2, 3.2), Vector3(-2.85, 1.5, 0.0), m["concrete"], Vector3(0.04, 0.0, 0.06))
	_box(root, "PierR", Vector3(1.55, 1.7, 3.2), Vector3(2.85, 1.25, 0.0), m["concrete"], Vector3(-0.05, 0.0, -0.08))
	_box(root, "FallenSlab", Vector3(4.1, 0.88, 0.92), Vector3(0.25, 0.88, 0.75), m["trim"], Vector3(0.45, 0.22, -0.18))
	_box(root, "FallenHeader", Vector3(4.8, 0.9, 2.4), Vector3(-0.7, 0.85, -0.6), m["body"], Vector3(-0.18, 0.15, 0.24))
	_box(root, "Scorch", Vector3(4.6, 0.12, 2.8), Vector3(0.0, 0.46, 0.2), m["scorch"])


static func _build_winch_mast(root: Node3D, m: Dictionary) -> void:
	# Concrete base pad + 4 splayed pylon legs tapering to tall mast
	_box(root, "Pad", Vector3(4.6, 0.55, 4.6), Vector3(0.0, 0.275, 0.0), m["concrete"])
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(root, "Leg", Vector3(0.42, 4.4, 0.42), Vector3(sx * 1.35, 2.4, sz * 1.35), m["trim"],
				Vector3(-sz * 0.22, 0.0, sx * 0.22))
	# Central tall mast column (9.2 m silhouette!)
	_box(root, "Mast", Vector3(1.15, 7.2, 1.15), Vector3(0.0, 5.1, -0.1), m["body"])
	for y in [3.2, 5.4, 7.4]:
		_box(root, "MastCollar", Vector3(1.48, 0.28, 1.48), Vector3(0.0, y, -0.1), m["accent"])
	# Cantilevered forward boom arm + pulley head + amber beacon
	_box(root, "Boom", Vector3(0.72, 0.72, 4.8), Vector3(0.0, 8.35, 1.35), m["body"])
	_box(root, "StayStrut", Vector3(0.28, 2.4, 0.28), Vector3(0.0, 7.35, 1.55), m["trim"], Vector3(-0.78, 0.0, 0.0))
	_cyl(root, "Pulley", 0.55, 0.55, 0.34, Vector3(0.0, 7.85, 3.35), m["accent"], Vector3(0.0, 0.0, PI * 0.5), 14)
	_cyl(root, "CableDrop", 0.07, 0.07, 5.4, Vector3(0.0, 5.2, 3.35), m["dark"], Vector3.ZERO, 8)
	_cyl(root, "BeaconCap", 0.42, 0.52, 0.6, Vector3(0.0, 9.0, -0.1), m["glow"], Vector3.ZERO, 12)
	# Oversized horizontal cable spool drum mid-mast
	_cyl(root, "SpoolCore", 1.18, 1.18, 2.2, Vector3(0.0, 4.15, 0.85), m["dark"], Vector3(0.0, 0.0, PI * 0.5), 18)
	for sx in [-1.15, 1.15]:
		_cyl(root, "SpoolFlange", 1.65, 1.65, 0.24, Vector3(sx, 4.15, 0.85), m["accent"], Vector3(0.0, 0.0, PI * 0.5), 18)
	# Launch cage bay door at foot (+Z)
	_box(root, "CageFrame", Vector3(2.4, 2.1, 1.3), Vector3(0.0, 1.45, 1.25), m["trim"])
	_box(root, "CageVoid", Vector3(1.8, 1.65, 0.45), Vector3(0.0, 1.35, 1.75), m["dark"])
	_box(root, "CageGlow", Vector3(1.1, 0.85, 0.14), Vector3(0.0, 1.3, 1.92), m["glow"])


static func _remains_winch_mast(root: Node3D, m: Dictionary) -> void:
	_box(root, "Pad", Vector3(4.6, 0.55, 4.6), Vector3(0.0, 0.275, 0.0), m["concrete"])
	_box(root, "MastStump", Vector3(1.1, 2.2, 1.1), Vector3(-0.2, 1.45, -0.1), m["body"], Vector3(0.28, 0.12, -0.35))
	_cyl(root, "FallenSpool", 1.55, 1.55, 2.0, Vector3(1.4, 1.2, 1.3), m["trim"], Vector3(0.42, 0.2, 1.1), 16)
	_box(root, "FallenBoom", Vector3(0.65, 0.65, 4.2), Vector3(-1.3, 0.72, 1.5), m["body"], Vector3(0.08, -0.5, 0.12))
	_box(root, "Scorch", Vector3(3.4, 0.12, 3.4), Vector3(0.0, 0.56, 0.2), m["scorch"])


static func _build_mooring_capstan(root: Node3D, m: Dictionary) -> void:
	# Stepped heavy plinth + flanking mooring bollard horns
	_box(root, "Plinth", Vector3(5.4, 0.75, 5.4), Vector3(0.0, 0.375, 0.0), m["concrete"])
	_box(root, "UpperPlinth", Vector3(4.4, 0.65, 4.2), Vector3(0.0, 1.05, -0.15), m["concrete"])
	for sx in [-1.0, 1.0]:
		_cyl(root, "Bollard", 0.42, 0.48, 1.45, Vector3(sx * 2.1, 1.4, 1.85), m["trim"], Vector3(0.0, 0.0, -sx * 0.14), 12)
		_cyl(root, "BollardCap", 0.58, 0.52, 0.22, Vector3(sx * 2.18, 2.1, 1.85), m["accent"], Vector3.ZERO, 12)
	# Wide waisted capstan drum with hawser wrap & radial bars
	_cyl(root, "CapstanBase", 1.85, 2.05, 0.45, Vector3(0.0, 1.6, -0.2), m["trim"], Vector3.ZERO, 18)
	_cyl(root, "CapstanWaist", 1.32, 1.45, 2.0, Vector3(0.0, 2.75, -0.2), m["dark"], Vector3.ZERO, 18)
	_cyl(root, "CapstanBody", 1.52, 1.52, 0.42, Vector3(0.0, 2.35, -0.2), m["body"], Vector3.ZERO, 18)
	_cyl(root, "CapstanHead", 1.95, 1.72, 0.65, Vector3(0.0, 4.05, -0.2), m["body"], Vector3.ZERO, 18)
	_cyl(root, "CapstanCap", 0.95, 1.25, 0.42, Vector3(0.0, 4.55, -0.2), m["accent"], Vector3.ZERO, 14)
	for i in 4:
		var ang := float(i) * PI * 0.5 + 0.35
		_box(root, "Bar_%d" % i, Vector3(0.24, 0.22, 4.6), Vector3(0.0, 4.12, -0.2), m["timber"], Vector3(0.0, ang, 0.0))
	# Arched dockside hatch door on plinth front (+Z) + diagonal harpoon guide rail
	_box(root, "HatchFrame", Vector3(2.0, 1.55, 0.5), Vector3(0.0, 1.0, 2.25), m["brass"])
	_box(root, "HatchVoid", Vector3(1.45, 1.18, 0.25), Vector3(0.0, 0.95, 2.42), m["dark"])
	_box(root, "HatchGlow", Vector3(0.85, 0.62, 0.12), Vector3(0.0, 0.92, 2.48), m["glow"])
	_box(root, "HarpoonRail", Vector3(0.45, 0.42, 3.8), Vector3(1.55, 2.65, 0.95), m["accent"], Vector3(0.42, -0.22, 0.0))


static func _remains_mooring_capstan(root: Node3D, m: Dictionary) -> void:
	_box(root, "Plinth", Vector3(5.4, 0.75, 5.4), Vector3(0.0, 0.375, 0.0), m["concrete"])
	_cyl(root, "TippedDrum", 1.75, 1.9, 1.25, Vector3(-0.2, 1.25, -0.25), m["body"], Vector3(0.48, 0.15, 0.28), 16)
	_cyl(root, "BollardStub", 0.42, 0.46, 0.95, Vector3(2.05, 1.15, 1.8), m["trim"], Vector3(0.24, 0.0, -0.32), 12)
	_box(root, "BrokenBar", Vector3(0.24, 0.22, 2.9), Vector3(0.8, 0.85, 1.65), m["timber"], Vector3(0.0, 0.7, 0.06))
	_box(root, "Scorch", Vector3(3.4, 0.12, 3.2), Vector3(0.0, 0.76, 0.15), m["scorch"])


static func _build_generic_depot(root: Node3D, size: Vector3, m: Dictionary) -> void:
	_box(root, "Pad", Vector3(size.x, 0.5, size.z), Vector3(0.0, 0.25, 0.0), m["concrete"])
	_box(root, "Hull", Vector3(size.x * 0.82, size.y * 0.72, size.z * 0.78), Vector3(0.0, size.y * 0.4, 0.0), m["body"])
	_box(root, "Roof", Vector3(size.x * 0.9, 0.48, size.z * 0.86), Vector3(0.0, size.y * 0.79, 0.0), m["trim"])
	_box(root, "BayVoid", Vector3(size.x * 0.42, size.y * 0.42, 0.3), Vector3(0.0, size.y * 0.26, size.z * 0.39), m["dark"])
	_box(root, "BayGlow", Vector3(size.x * 0.26, size.y * 0.24, 0.12), Vector3(0.0, size.y * 0.24, size.z * 0.44), m["glow"])
