extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const DISTANT := ["sky_mesa.glb", "sky_loom.glb", "sky_blades.glb", "sky_cradle.glb"]
const WorldLook := preload("res://src/presentation/world_look.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const LOOK := {
	"key": WorldLook.ROWS[3]["sun_color"],
	"key_rotation": WorldLook.ROWS[3]["sun_rotation"],
	"fill": WorldLook.ROWS[3]["fill_color"],
	"ambient": WorldLook.ROWS[3]["ambient"],
	"haze": WorldLook.ROWS[3]["haze"],
	"cloud": WorldLook.ROWS[3]["cloud"],
	"stone": Color("c8bda5"),
	"fascia": Color("8a8070"),
	"pillar": Color("9f9480"),
	"bone": Color("d2c5a5"),
	"petrol": Color("53686d"),
	"charcoal": Color("242a28"),
	"catch_edge": Color("e5a044"),
}
const PETROL_PROPS := ["prop_crate.glb", "prop_spool.glb", "prop_bench.glb", "prop_pot.glb", "prop_bearing.glb"]
const DECK_PIECES := [
	"bridge_skin.glb", "return_ramp_skin.glb", "net_edge.glb", "net_shoe.glb", "ferry_cradle.glb",
	"thermal_vent.glb", "anchor_mast.glb", "anchor_eye.glb", "anchor_collar.glb",
	"w3_tram_tower.glb", "w3_ore_bucket.glb", "w3_lightning_rod.glb", "w3_kite_ring.glb",
]
const STONE_PIECES := ["w3_shiprock_dike.glb", "w3_balanced_hoodoo.glb"]

const TEX_CLOUD_STONE_ALBEDO := "res://assets/textures/pbr/nb3_w3_cloud_stone_albedo.png"
const TEX_CLOUD_STONE_NORMAL := "res://assets/textures/pbr/nb3_w3_cloud_stone_normal.png"
const TEX_CLOUD_STONE_ROUGHNESS := "res://assets/textures/pbr/nb3_w3_cloud_stone_roughness.png"
const TEX_AERIAL_DECK_ALBEDO := "res://assets/textures/pbr/w3_ash_planks_albedo.png"
const TEX_AERIAL_DECK_NORMAL := "res://assets/textures/pbr/w3_ash_planks_normal.png"
const TEX_AERIAL_DECK_ROUGHNESS := "res://assets/textures/pbr/w3_ash_planks_roughness.png"
const TEX_SAILCLOTH_ALBEDO := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png"
const TEX_SAILCLOTH_NORMAL := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_normal.png"
const TEX_SAILCLOTH_ROUGHNESS := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_roughness.png"
const TEX_BRAIDED_NET_ALBEDO := "res://assets/textures/pbr/nb3_w3_braided_net_albedo.png"
const TEX_BRAIDED_NET_NORMAL := "res://assets/textures/pbr/nb3_w3_braided_net_normal.png"
const TEX_BRAIDED_NET_ROUGHNESS := "res://assets/textures/pbr/nb3_w3_braided_net_roughness.png"
const TEX_WIND_RIBBON_MASK := "res://assets/textures/pbr/nb3_w3_wind_ribbon_mask.png"

const ISLAND_SHADER: Shader = preload("res://assets/shaders/highdraft_island_stone.gdshader")
const CATCH_FLOOR_SHADER: Shader = preload("res://assets/shaders/highdraft_catch_floor.gdshader")
const THERMAL_AIR_SHADER: Shader = preload("res://assets/shaders/highdraft_thermal_air.gdshader")

static var _pieces := {}
static var _warned_aerial := false


static func reset_for_tests() -> void:
	_pieces.clear()
	_warned_aerial = false


static func _tex(path: String) -> Texture2D:
	var key := "__tex:" + path
	if _pieces.has(key):
		return _pieces[key] as Texture2D
	var loaded: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_pieces[key] = loaded
	return loaded


static func island_material() -> ShaderMaterial:
	if _pieces.has("__island_mat"):
		return _pieces["__island_mat"] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = ISLAND_SHADER
	var alb := _tex(TEX_CLOUD_STONE_ALBEDO)
	var nrm := _tex(TEX_CLOUD_STONE_NORMAL)
	var rgh := _tex(TEX_CLOUD_STONE_ROUGHNESS)
	if alb != null:
		mat.set_shader_parameter("stone_albedo", alb)
	if nrm != null:
		mat.set_shader_parameter("stone_normal", nrm)
	if rgh != null:
		mat.set_shader_parameter("stone_roughness", rgh)
	_pieces["__island_mat"] = mat
	return mat


static func catch_floor_material(net_height: float = 10.0, net_pitch: float = 4.0) -> ShaderMaterial:
	var key := "__catch_mat:%.2f:%.2f" % [net_height, net_pitch]
	if _pieces.has(key):
		return _pieces[key] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = CATCH_FLOOR_SHADER
	var alb := _tex(TEX_CLOUD_STONE_ALBEDO)
	var nrm := _tex(TEX_CLOUD_STONE_NORMAL)
	var rgh := _tex(TEX_CLOUD_STONE_ROUGHNESS)
	var deck := _tex(TEX_AERIAL_DECK_ALBEDO)
	if alb != null:
		mat.set_shader_parameter("floor_map", alb)
		mat.set_shader_parameter("stone_albedo", alb)
	if nrm != null:
		mat.set_shader_parameter("stone_normal", nrm)
	if rgh != null:
		mat.set_shader_parameter("stone_roughness", rgh)
	if deck != null:
		mat.set_shader_parameter("deck_albedo", deck)
	mat.set_shader_parameter("stone_tint", Color("d4ccbc"))
	mat.set_shader_parameter("cord_tint", LOOK["bone"])
	mat.set_shader_parameter("deck_tint", Color("3a5266"))
	mat.set_shader_parameter("net_height", net_height)
	mat.set_shader_parameter("net_pitch", net_pitch)
	_pieces[key] = mat
	return mat


static func thermal_air_material() -> ShaderMaterial:
	if _pieces.has("__thermal_air_mat"):
		return _pieces["__thermal_air_mat"] as ShaderMaterial
	var mat := ShaderMaterial.new()
	mat.shader = THERMAL_AIR_SHADER
	var mask := _tex(TEX_WIND_RIBBON_MASK)
	if mask != null:
		mat.set_shader_parameter("wind_ribbon_map", mask)
	_pieces["__thermal_air_mat"] = mat
	return mat


static func bind_fx_textures(fx: Node) -> void:
	if fx == null:
		return
	var braid_alb := _tex(TEX_BRAIDED_NET_ALBEDO)
	var braid_nrm := _tex(TEX_BRAIDED_NET_NORMAL)
	var braid_rgh := _tex(TEX_BRAIDED_NET_ROUGHNESS)
	if "chunks" in fx and fx.chunks is Dictionary:
		for mat in (fx.chunks as Dictionary).values():
			if mat is ShaderMaterial:
				var sm := mat as ShaderMaterial
				if braid_alb != null:
					sm.set_shader_parameter("net_braid_map", braid_alb)
				if braid_nrm != null:
					sm.set_shader_parameter("net_braid_normal", braid_nrm)
				if braid_rgh != null:
					sm.set_shader_parameter("net_braid_roughness", braid_rgh)
	var ribbon_mask := _tex(TEX_WIND_RIBBON_MASK)
	if ribbon_mask != null and "thermals" in fx and fx.thermals is Array:
		for row in fx.thermals:
			if row is Dictionary and row.get("material") is ShaderMaterial:
				(row["material"] as ShaderMaterial).set_shader_parameter("wind_ribbon_map", ribbon_mask)


static func _apply_pbr(mat: BaseMaterial3D, alb_path: String, nrm_path: String, rgh_path: String, scale: float, normal_scale: float, use_albedo: bool = true) -> void:
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(scale, scale, scale)
	if use_albedo:
		var alb := _tex(alb_path)
		if alb != null:
			mat.albedo_texture = alb
	var nrm := _tex(nrm_path)
	if nrm != null:
		mat.normal_enabled = true
		mat.normal_texture = nrm
		mat.normal_scale = normal_scale
	var rgh := _tex(rgh_path)
	if rgh != null:
		mat.roughness_texture = rgh
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED


# Aerial deck plates for a floor whose UVs are already laid in metres.
static func park_surface(mesh_name: String, source: BaseMaterial3D) -> Material:
	if mesh_name == "net_deck":
		return catch_floor_material(0.0, 1.25)
	if mesh_name.begins_with("landmark_spire"):
		if not _pieces.has("park_spire"):
			var sm := ShaderMaterial.new()
			sm.shader = load("res://assets/park/crown_spire.gdshader")
			sm.set_shader_parameter("marks", load("res://assets/park/crown_spire_marks.webp"))
			_pieces["park_spire"] = sm
		return _pieces["park_spire"]
	var rope := mesh_name.begins_with("net_deck")
	if not rope and mesh_name not in ["windward_mesa", "leeward_mesa", "sunwheel_bend"] \
			and not mesh_name.begins_with("mesa_lip_kicker") and not mesh_name.begins_with("mesa_shelf_edge") \
			and not mesh_name.begins_with("landmark_sky_island"):
		return source
	var cliff := mesh_name.begins_with("landmark_")
	var key := "park_net" if rope else ("park_cliff" if cliff else "park_stone")
	if cliff and not _pieces.has(key):
		_pieces[key] = WorldSurface.unpainted_rock()
	if not _pieces.has(key):
		var mat := source.duplicate() as BaseMaterial3D
		mat.uv1_world_triplanar = true
		if rope:
			_apply_pbr(mat, TEX_BRAIDED_NET_ALBEDO, TEX_BRAIDED_NET_NORMAL, TEX_BRAIDED_NET_ROUGHNESS, 0.10, 0.86)
		else:
			_apply_pbr(mat, TEX_CLOUD_STONE_ALBEDO, TEX_CLOUD_STONE_NORMAL, TEX_CLOUD_STONE_ROUGHNESS, 0.06, 1.0)
		_pieces[key] = mat
	return _pieces[key]


static func for_piece(file: String, source: Material) -> Material:
	if file == "thermal_air.glb":
		return thermal_air_material()
	if not (source is BaseMaterial3D) or file == "prop_lamp_glass.glb":
		return source
	var is_prop := file.begins_with("prop_")
	var is_sail := file == "prop_sail.glb"
	var is_deck := file in DECK_PIECES
	var is_stone := file in STONE_PIECES
	if not (is_prop or is_deck or is_stone):
		return source
	var key := [source, file]
	if not _pieces.has(key):
		var finish := source.duplicate() as BaseMaterial3D
		finish.vertex_color_use_as_albedo = true
		if is_sail:
			finish.cull_mode = BaseMaterial3D.CULL_DISABLED
			finish.roughness = 0.92
			finish.metallic = 0.0
			finish.metallic_specular = 0.12
			_apply_pbr(finish, TEX_SAILCLOTH_ALBEDO, TEX_SAILCLOTH_NORMAL, TEX_SAILCLOTH_ROUGHNESS, 0.42, 0.65, true)
		elif is_prop:
			finish.albedo_color = prop_tint(file)
			finish.roughness = 0.9
			finish.metallic_specular = 0.2
			if file in PETROL_PROPS:
				_apply_pbr(finish, TEX_AERIAL_DECK_ALBEDO, TEX_AERIAL_DECK_NORMAL, TEX_AERIAL_DECK_ROUGHNESS, 0.55, 0.72, false)
			else:
				_apply_pbr(finish, TEX_CLOUD_STONE_ALBEDO, TEX_CLOUD_STONE_NORMAL, TEX_CLOUD_STONE_ROUGHNESS, 0.45, 0.60, false)
		elif is_deck:
			finish.roughness = clampf(finish.roughness, 0.62, 0.92)
			finish.metallic = 0.02
			finish.albedo_color = finish.albedo_color.lerp(Color(1.08, 1.06, 1.02), 0.35)
			_apply_pbr(finish, TEX_AERIAL_DECK_ALBEDO, TEX_AERIAL_DECK_NORMAL, TEX_AERIAL_DECK_ROUGHNESS, 0.28, 0.86, true)
		elif is_stone:
			finish.roughness = 0.94
			finish.metallic = 0.0
			finish.metallic_specular = 0.15
			_apply_pbr(finish, TEX_CLOUD_STONE_ALBEDO, TEX_CLOUD_STONE_NORMAL, TEX_CLOUD_STONE_ROUGHNESS, 0.075, 0.80, true)
		_pieces[key] = finish
	return _pieces[key]


static func prop_tint(file: String) -> Color:
	if file in PETROL_PROPS:
		return (LOOK["petrol"] as Color).lerp(Color.WHITE, 0.3)
	return (LOOK["bone"] as Color).lerp(Color.WHITE, 0.45)


static func aerial_mesh(source: Mesh) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var bounds := source.get_aabb()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var original := source.surface_get_material(surface) as BaseMaterial3D
		if arrays[Mesh.ARRAY_COLOR] == null or arrays[Mesh.ARRAY_COLOR].size() != arrays[Mesh.ARRAY_VERTEX].size() or original == null:
			if not _warned_aerial:
				_warned_aerial = true
				push_warning("highdraft_finishes: malformed aerial mesh; skipping piece")
			return null
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in colors.size():
			var height := clampf((vertices[i].y - bounds.position.y) / maxf(bounds.size.y, 0.01), 0.0, 1.0)
			var sky := (LOOK["haze"] as Color).lerp(LOOK["fill"], height).srgb_to_linear()
			var value := lerpf(0.5, 1.05, height)
			colors[i] = colors[i].lerp(sky, lerpf(0.55, 0.4, height)) * Color(value, value, value)
		arrays[Mesh.ARRAY_COLOR] = colors
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays)
		var material := original.duplicate() as BaseMaterial3D
		material.vertex_color_use_as_albedo = true
		material.roughness = 0.95
		material.metallic_specular = 0.0
		var stone_alb := _tex(TEX_CLOUD_STONE_ALBEDO)
		var stone_nrm := _tex(TEX_CLOUD_STONE_NORMAL)
		if stone_alb != null:
			material.albedo_texture = stone_alb
		if stone_nrm != null:
			material.normal_enabled = true
			material.normal_texture = stone_nrm
			material.normal_scale = 0.78
		if stone_alb != null or stone_nrm != null:
			material.uv1_triplanar = true
			material.uv1_scale = Vector3(0.028, 0.028, 0.028)
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mesh.surface_set_material(surface, material)
	return mesh
