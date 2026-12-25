extends RefCounted

const SpillwayScenery := preload("res://src/presentation/spillway_scenery.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const Palette := preload("res://src/core/palette.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
# Loaded on first use, so the title and World 1 never pull in the second world's scenery.
const DIG_SCENERY := "res://src/presentation/dig_scenery.gd"
# Asks dress_rock for the park's rock on a basalt model that is painted and has no mask for the scans.
const PLAIN_ROCK := "plain_rock"

static var _w1_extra_cache := {}
static var _w2_cache := {}
static var _w3_cache := {}
static var _errors: Array[String] = []
static var _prewarmed_worlds := {}
static var _plain_rock: ShaderMaterial = null


static func reset_for_tests() -> void:
	_w1_extra_cache.clear()
	_w2_cache.clear()
	_w3_cache.clear()
	_errors.clear()
	_prewarmed_worlds.clear()
	_plain_rock = null


static func last_errors() -> Array[String]:
	return _errors.duplicate()


static func clear_errors() -> void:
	_errors.clear()


static func has_surface(world_num: int, mat_name: String) -> bool:
	var table: Dictionary = EnemyCampBodies.MATERIAL_SURFACES.get(world_num, {})
	return table.has(mat_name)


static func _report(message: String, error_sink: Callable) -> void:
	_errors.append(message)
	if error_sink.is_valid():
		error_sink.call(message)
	else:
		push_error(message)


static func resolve(world_num: int, mat_name: String, unique := false, error_sink := Callable()) -> Material:
	var table: Dictionary = EnemyCampBodies.MATERIAL_SURFACES.get(world_num, {})
	if not table.has(mat_name):
		var msg := "camp_surfaces: unmapped material '%s' for world %d" % [mat_name, world_num]
		_report(msg, error_sink)
		return null
	var spec: Dictionary = table[mat_name]
	var source := String(spec.get("source", ""))
	if source == "lamp":
		return null
	if source == "w1":
		var kind := String(spec["kind"])
		var base := SpillwayScenery.w1_pbr_material(kind)
		if base == null:
			var msg := "camp_surfaces: missing w1_pbr_material('%s') for '%s'" % [kind, mat_name]
			_report(msg, error_sink)
			return null
		if unique:
			var copy := base.duplicate() as ShaderMaterial
			copy.set_meta("camp_surface_kind", kind)
			copy.set_meta("camp_base_tint", copy.get_shader_parameter("tint_color"))
			return copy
		return base
	if source == "w1_pending":
		var kind := String(spec["kind"])
		if SpillwayScenery.W1_PBR_SETS.has(kind):
			var ready := SpillwayScenery.w1_pbr_material(kind)
			if unique and ready != null:
				var copy := ready.duplicate() as ShaderMaterial
				copy.set_meta("camp_surface_kind", kind)
				copy.set_meta("camp_base_tint", copy.get_shader_parameter("tint_color"))
				return copy
			return ready
		# Temporary fallback ONLY for timber until the building artist's branch adds W1_PBR_SETS["timber"].
		return null
	if source == "w2":
		var kind := String(spec["kind"])
		var base_w2 := _w2_pbr_material(kind)
		if base_w2 == null:
			var msg := "camp_surfaces: missing NB3_W2_PBR['%s'] for '%s'" % [kind, mat_name]
			_report(msg, error_sink)
			return null
		if unique:
			var copy_w2 := base_w2.duplicate() as StandardMaterial3D
			copy_w2.set_meta("camp_surface_kind", kind)
			copy_w2.set_meta("camp_base_color", copy_w2.albedo_color)
			if bool(spec.get("scorch", false)):
				var scorched := copy_w2.albedo_color.darkened(0.55)
				copy_w2.albedo_color = scorched
				copy_w2.set_meta("camp_base_color", scorched)
			return copy_w2
		return base_w2
	# The single columns bring their edges and joints in the mesh; every piece shares the one finish.
	if source == "basalt_cliff":
		return load(DIG_SCENERY).basalt_cliff_material()
	if source == "w3":
		var kind_w3 := String(spec["kind"])
		var base_w3 := _w3_pbr_material(kind_w3)
		if base_w3 == null:
			var msg_w3 := "camp_surfaces: missing Highdraft PBR['%s'] for '%s'" % [kind_w3, mat_name]
			_report(msg_w3, error_sink)
			return null
		if unique:
			var copy_w3 := base_w3.duplicate() as StandardMaterial3D
			copy_w3.set_meta("camp_surface_kind", kind_w3)
			copy_w3.set_meta("camp_base_color", copy_w3.albedo_color)
			return copy_w3
		return base_w3
	var err := "camp_surfaces: unknown source '%s' for '%s'" % [source, mat_name]
	_report(err, error_sink)
	return null


static func w1_extra_material(slot: String) -> StandardMaterial3D:
	return _w1_extra_material(slot)


static func _w1_extra_material(slot: String) -> StandardMaterial3D:
	if _w1_extra_cache.has(slot):
		return _w1_extra_cache[slot] as StandardMaterial3D
	var specs := {
		"brick": {"prefix": "w1_brick", "tile": 2.4, "normal": 1.0, "rough": 0.90, "tint": Color(0.92, 0.88, 0.84)},
		"timber": {"prefix": "w1_timber_beam", "tile": 3.0, "normal": 0.96, "rough": 0.86, "tint": Color(1.05, 1.00, 0.95)},
	}
	if not specs.has(slot):
		return null
	var cfg: Dictionary = specs[slot]
	var mat := StandardMaterial3D.new()
	mat.resource_name = "camp_w1_" + slot
	mat.albedo_color = cfg["tint"]
	mat.roughness = float(cfg["rough"])
	var base := "res://assets/textures/pbr/" + String(cfg["prefix"])
	if ResourceLoader.exists(base + "_albedo.png"):
		mat.albedo_texture = load(base + "_albedo.png") as Texture2D
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE / float(cfg["tile"])
	if ResourceLoader.exists(base + "_normal.png"):
		mat.normal_enabled = true
		mat.normal_texture = load(base + "_normal.png") as Texture2D
		mat.normal_scale = float(cfg["normal"])
	if ResourceLoader.exists(base + "_roughness.png"):
		mat.roughness_texture = load(base + "_roughness.png") as Texture2D
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	_w1_extra_cache[slot] = mat
	return mat


# Dress every non-rock slot on secret housings and fronts using the game's existing
# World 1 (SpillwayScenery), World 2 (NB3_W2_PBR), and World 3 (Highdraft PBR) caches.
static func dress_secret_slots(root: Node) -> void:
	SpillwayScenery.dress_w1_slots(root)
	var w2_map := {
		"basalt_hex": "basalt_hex",
		"basalt_columns": "basalt_columns",
		"w2_timber_beam": "timber_beam",
		"timber_beam": "timber_beam",
		"timber_post": "timber_post",
		"steel": "quarry_iron",
	}
	var w3_map := {
		"ash_beam": "ash_beam",
		"cast_bronze": "cast_bronze",
	}
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		for i in view.mesh.get_surface_count():
			var src := view.mesh.surface_get_material(i)
			if src == null:
				continue
			var slot := src.resource_name
			var mat: Material = null
			if w2_map.has(slot):
				mat = _w2_pbr_material(String(w2_map[slot]))
			elif w3_map.has(slot):
				mat = _w3_pbr_material(String(w3_map[slot]))
			elif slot in ["brick", "timber"]:
				mat = _w1_extra_material(slot)
			if mat != null:
				view.set_surface_override_material(i, mat)
# The Dig's stone, timber and iron for a shape drawn outside the Dig.
static func w2_material(slot: String) -> StandardMaterial3D:
	return _w2_pbr_material(slot)


# The textures w2_material() reads for a slot, for whoever means to have them in hand early.
static func w2_files(slot: String) -> Array[String]:
	var cfg: Dictionary = load(DIG_SCENERY).NB3_W2_PBR.get(slot, {})
	if cfg.is_empty():
		return []
	var base := "res://assets/textures/pbr/" + String(cfg["prefix"])
	return [String(cfg.get("albedo_path", base + "_albedo.png")), base + "_normal.png", base + "_roughness.png"]


static func _w3_pbr_material(slot: String) -> StandardMaterial3D:
	if _w3_cache.has(slot):
		return _w3_cache[slot] as StandardMaterial3D
	# Load Highdraft finishes lazily on first use (never preload at top; boot_ending_lazy_test guards that).
	var hd := load("res://src/presentation/highdraft_finishes.gd")
	var specs := {
		"canvas": {"prefix": "nb3_w3_sailcloth_canopy", "tint": Color.WHITE, "rough": 0.90, "metal": 0.0, "tile": 4.0, "normal": 0.65, "albedo": true, "triplanar": true},
		"deck": {"prefix": "w3_ash_planks", "tint": Color.WHITE, "rough": 0.82, "metal": 0.02, "tile": 3.2, "normal": 0.82, "albedo": true, "triplanar": true},
		"ash_spar": {"prefix": "w3_ash_spar", "tint": Color.WHITE, "rough": 0.84, "metal": 0.02, "tile": 3.0, "normal": 0.78, "albedo": true, "triplanar": true},
		"ash_beam": {"prefix": "w3_ash_beam", "tint": Color.WHITE, "rough": 0.84, "metal": 0.02, "tile": 3.0, "normal": 0.78, "albedo": true, "triplanar": true},
		"ash_planks": {"prefix": "w3_ash_planks", "tint": Color.WHITE, "rough": 0.80, "metal": 0.02, "tile": 3.2, "normal": 0.85, "albedo": true, "triplanar": true},
		"rope": {"prefix": "w3_tarred_rope", "tint": Color(1.06, 1.03, 0.98), "rough": 0.88, "metal": 0.0, "tile": 1.0, "normal": 0.92, "albedo": true, "triplanar": false},
		"tarred_rope": {"prefix": "w3_tarred_rope", "tint": Color(1.06, 1.03, 0.98), "rough": 0.88, "metal": 0.0, "tile": 1.0, "normal": 0.92, "albedo": true, "triplanar": false},
		"net": {"prefix": "nb3_w3_braided_net", "tint": Color.WHITE, "rough": 0.92, "metal": 0.0, "tile": 2.4, "normal": 0.86, "albedo": true, "triplanar": true},
		"bronze": {"prefix": "w3_cast_bronze", "tint": Color(1.12, 1.08, 1.02), "rough": 0.60, "metal": 0.28, "tile": 2.4, "normal": 0.42, "albedo": true, "triplanar": true},
		"cast_bronze": {"prefix": "w3_cast_bronze", "tint": Color(1.12, 1.08, 1.02), "rough": 0.60, "metal": 0.28, "tile": 2.4, "normal": 0.42, "albedo": true, "triplanar": true},
		"worn_iron": {"prefix": "nb3_w2_quarry_iron", "tint": Color(0.62, 0.59, 0.56), "rough": 0.56, "metal": 0.58, "tile": 2.2, "normal": 0.72, "albedo": true, "triplanar": true},
		"riveted_plate": {"prefix": "nb3_riveted_gyro_metal", "albedo_path": "res://assets/textures/riveted-gyro-metal.webp", "tint": Color(0.76, 0.73, 0.68), "rough": 0.54, "metal": 0.52, "tile": 2.2, "normal": 0.80, "albedo": true, "triplanar": true},
		"weathered_wood": {"prefix": "nb3_w2_timber_shoring", "tint": Color(0.88, 0.83, 0.75), "rough": 0.84, "metal": 0.02, "tile": 3.0, "normal": 0.85, "albedo": true, "triplanar": true},
		"glass": {"prefix": "nb3_w3_sailcloth_canopy", "tint": Color(0.84, 0.92, 0.98, 0.48), "rough": 0.12, "metal": 0.05, "tile": 3.0, "normal": 0.0, "albedo": false, "triplanar": true, "transparent": true},
		"dye": {"prefix": "nb3_w3_sailcloth_canopy", "tint": Color(0.95, 0.94, 0.92), "rough": 0.18, "metal": 0.04, "tile": 3.0, "normal": 0.0, "albedo": false, "triplanar": true},
		"scorch": {"prefix": "nb3_w3_sailcloth_canopy", "tint": Color.WHITE, "rough": 0.96, "metal": 0.0, "tile": 3.5, "normal": 0.45, "albedo": false, "triplanar": true},
	}
	if not specs.has(slot):
		return null
	var cfg: Dictionary = specs[slot]
	var vc := StandardMaterial3D.new()
	vc.resource_name = "camp_w3_" + slot
	vc.vertex_color_use_as_albedo = true
	vc.albedo_color = cfg["tint"]
	vc.roughness = float(cfg["rough"])
	vc.metallic = float(cfg["metal"])
	if bool(cfg.get("transparent", false)):
		vc.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var use_triplanar := bool(cfg.get("triplanar", true))
	var base := "res://assets/textures/pbr/" + String(cfg["prefix"])
	var alb_path := String(cfg.get("albedo_path", base + "_albedo.png"))
	var n_path := base + "_normal.png"
	var r_path := base + "_roughness.png"
	if bool(cfg["albedo"]) and ResourceLoader.exists(alb_path):
		vc.albedo_texture = load(alb_path) as Texture2D
		vc.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		vc.uv1_triplanar = use_triplanar
		vc.uv1_world_triplanar = false
		vc.uv1_scale = Vector3.ONE / float(cfg["tile"]) if use_triplanar else Vector3.ONE
	if float(cfg["normal"]) > 0.0 and (hd != null or ResourceLoader.exists(n_path)):
		var n_tex := load(n_path) as Texture2D if ResourceLoader.exists(n_path) else null
		if n_tex != null:
			vc.uv1_triplanar = use_triplanar
			vc.uv1_world_triplanar = false
			vc.uv1_scale = Vector3.ONE / float(cfg["tile"]) if use_triplanar else Vector3.ONE
			vc.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			vc.normal_enabled = true
			vc.normal_texture = n_tex
			vc.normal_scale = float(cfg["normal"])
		var r_tex := load(r_path) as Texture2D if ResourceLoader.exists(r_path) else null
		if r_tex != null:
			vc.roughness_texture = r_tex
			vc.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	vc.set_meta("camp_base_color", vc.albedo_color)
	_w3_cache[slot] = vc
	return vc


static func _w2_pbr_material(slot: String) -> StandardMaterial3D:
	if _w2_cache.has(slot):
		return _w2_cache[slot] as StandardMaterial3D
	var sets: Dictionary = load(DIG_SCENERY).NB3_W2_PBR
	if not sets.has(slot):
		return null
	var cfg: Dictionary = sets[slot]
	var vc := StandardMaterial3D.new()
	vc.resource_name = "camp_w2_" + slot
	vc.vertex_color_use_as_albedo = true
	vc.albedo_color = cfg["tint"]
	vc.roughness = float(cfg["rough"])
	vc.metallic = float(cfg["metal"])
	var base := "res://assets/textures/pbr/" + String(cfg["prefix"])
	var alb_path := String(cfg.get("albedo_path", base + "_albedo.png"))
	var alb := load(alb_path) as Texture2D if ResourceLoader.exists(alb_path) else null
	if alb != null:
		vc.albedo_texture = alb
		vc.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		vc.uv1_triplanar = true
		vc.uv1_world_triplanar = bool(cfg["world"])
		vc.uv1_scale = Vector3.ONE / float(cfg["tile"])
		var n_path := base + "_normal.png"
		var n_tex := load(n_path) as Texture2D if ResourceLoader.exists(n_path) else null
		if n_tex != null:
			vc.normal_enabled = true
			vc.normal_texture = n_tex
			vc.normal_scale = float(cfg["normal"])
		var r_path := base + "_roughness.png"
		var r_tex := load(r_path) as Texture2D if ResourceLoader.exists(r_path) else null
		if r_tex != null:
			vc.roughness_texture = r_tex
			vc.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	else:
		Palette.surface_grain(vc)
	vc.set_meta("camp_base_color", vc.albedo_color)
	_w2_cache[slot] = vc
	return vc


static func apply_to_node(visual_root: Node3D, world_num: int, unique_materials := true) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	for node in visual_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or String(mi.name) == "Lamp":
			continue
		for s in mi.mesh.get_surface_count():
			var orig := mi.mesh.surface_get_material(s)
			if orig == null:
				continue
			var mat_name := String(orig.resource_name).to_lower()
			if mat_name == "lamp" or mat_name == "":
				continue
			var mapped := resolve(world_num, mat_name, unique_materials)
			if mapped != null:
				mi.set_surface_override_material(s, mapped)
			elif unique_materials and orig is StandardMaterial3D:
				# Only w1_pending (timber) keeps its original material until PBR lands.
				var copy := (orig as StandardMaterial3D).duplicate()
				copy.vertex_color_use_as_albedo = true
				copy.set_meta("camp_base_color", copy.albedo_color)
				mi.set_surface_override_material(s, copy)


# The surface pass only knows world one's rock; a park's scanned rock goes on by slot name.
static func dress_rock(visual_root: Node3D, slot: String) -> void:
	if slot == PLAIN_ROCK:
		_dress_plain_rock(visual_root)
		return
	var named := StandardMaterial3D.new()
	named.resource_name = slot
	for node in visual_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name == "rock":
				mi.set_surface_override_material(s, named)
	WorldSurface.dress(visual_root)


static func _dress_plain_rock(visual_root: Node3D) -> void:
	if _plain_rock == null:
		_plain_rock = WorldSurface.unpainted_rock()
	for view: MeshInstance3D in visual_root.find_children("*", "MeshInstance3D", true, false):
		for s in view.mesh.get_surface_count():
			if view.mesh.surface_get_material(s).resource_name in ["basalt_columns", "basalt_hex"]:
				view.set_surface_override_material(s, _plain_rock)


static func darken_node(visual_root: Node3D, hp_ratio: float) -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	var wear := 1.0 - clampf(hp_ratio, 0.0, 1.0)
	for node in visual_root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if String(mi.name) == "Lamp" or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.material_override
			if mat == null or mat.has_meta("camp_glow") or mat.has_meta("camp_lamp"):
				continue
			if mat is ShaderMaterial:
				var sm := mat as ShaderMaterial
				if not sm.has_meta("camp_base_tint"):
					sm.set_meta("camp_base_tint", sm.get_shader_parameter("tint_color"))
				var bt: Color = sm.get_meta("camp_base_tint")
				sm.set_shader_parameter("tint_color", bt.darkened(wear * 0.44).lerp(Color(0.20, 0.17, 0.16), wear * 0.22))
			elif mat is StandardMaterial3D:
				var std := mat as StandardMaterial3D
				if not std.has_meta("camp_base_color"):
					std.set_meta("camp_base_color", std.albedo_color)
				var bc: Color = std.get_meta("camp_base_color")
				std.albedo_color = bc.darkened(wear * 0.44).lerp(Palette.CHARCOAL, wear * 0.22)


static func prewarm(world_num: int) -> void:
	if _prewarmed_worlds.has(world_num):
		return
	_prewarmed_worlds[world_num] = true
	var table: Dictionary = EnemyCampBodies.MATERIAL_SURFACES.get(world_num, {})
	for mat_name in table:
		var spec: Dictionary = table[mat_name]
		if String(spec.get("source", "")) == "lamp":
			continue
		resolve(world_num, String(mat_name), false)
