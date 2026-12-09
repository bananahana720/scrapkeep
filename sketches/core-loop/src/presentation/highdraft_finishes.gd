extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const DISTANT := ["sky_mesa.glb", "sky_loom.glb", "sky_blades.glb", "sky_cradle.glb"]
const WorldLook := preload("res://src/presentation/world_look.gd")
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
	"bridge_skin.glb", "return_ramp_skin.glb", "net_edge.glb", "net_shoe.glb",
	"thermal_vent.glb", "anchor_mast.glb", "anchor_eye.glb", "anchor_collar.glb",
	"w3_tram_tower.glb", "w3_ore_bucket.glb", "w3_lightning_rod.glb", "w3_kite_ring.glb",
]
const STONE_PIECES := ["w3_shiprock_dike.glb", "w3_balanced_hoodoo.glb"]

const TEX_CLOUD_STONE_ALBEDO := "res://assets/textures/pbr/nb3_w3_cloud_stone_albedo.png"
const TEX_CLOUD_STONE_NORMAL := "res://assets/textures/pbr/nb3_w3_cloud_stone_normal.png"
const TEX_CLOUD_STONE_ROUGHNESS := "res://assets/textures/pbr/nb3_w3_cloud_stone_roughness.png"
const TEX_AERIAL_DECK_ALBEDO := "res://assets/textures/pbr/nb3_w3_aerial_deck_albedo.png"
const TEX_AERIAL_DECK_NORMAL := "res://assets/textures/pbr/nb3_w3_aerial_deck_normal.png"
const TEX_AERIAL_DECK_ROUGHNESS := "res://assets/textures/pbr/nb3_w3_aerial_deck_roughness.png"
const TEX_SAILCLOTH_ALBEDO := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png"
const TEX_SAILCLOTH_NORMAL := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_normal.png"
const TEX_SAILCLOTH_ROUGHNESS := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_roughness.png"
const TEX_BRAIDED_NET_ALBEDO := "res://assets/textures/pbr/nb3_w3_braided_net_albedo.png"
const TEX_BRAIDED_NET_NORMAL := "res://assets/textures/pbr/nb3_w3_braided_net_normal.png"
const TEX_BRAIDED_NET_ROUGHNESS := "res://assets/textures/pbr/nb3_w3_braided_net_roughness.png"
const TEX_WIND_RIBBON_MASK := "res://assets/textures/pbr/nb3_w3_wind_ribbon_mask.png"

const ISLAND_SHADER_CODE := """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_roughness : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float uv_scale = 0.115;
uniform float detail_strength = 0.72;
uniform float normal_depth = 0.95;
uniform vec3 shadow_cool_tint : source_color = vec3(0.28, 0.48, 0.72);
uniform vec3 key_dir = vec3(0.38, 0.68, -0.62);

varying vec3 world_pos;
varying vec3 world_nrm;

vec3 tri_sample(sampler2D tex, vec3 p, vec3 w) {
	vec3 sx = texture(tex, p.zy).rgb;
	vec3 sy = texture(tex, p.xz).rgb;
	vec3 sz = texture(tex, p.xy).rgb;
	return sx * w.x + sy * w.y + sz * w.z;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(world_nrm);
	vec3 w = pow(abs(wn), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 p = world_pos * uv_scale;

	float fade = env_footprint_fade(world_pos, uv_scale, 0.25, 1.15);
	vec3 tex_col = tri_sample(stone_albedo, p, w);
	float rough_val = tri_sample(stone_roughness, p, w).r;
	vec3 nrm_sample = tri_sample(stone_normal, p, w);

	// Bolt-free carved limestone/sandstone sky-island strata grounded with cool cerulean shadow.
	vec3 albedo = COLOR.rgb * mix(vec3(1.0), clamp(tex_col * 1.18, vec3(0.42), vec3(1.22)), detail_strength * fade);
	float strata = env_ink_seam_mask(vec2(world_pos.x * 0.035, world_pos.y * 0.20), 0.042, 0.16, 0.65) * (1.0 - abs(wn.y));
	albedo = env_apply_ink_seam(albedo, vec3(0.14, 0.18, 0.25), strata * 0.46);
	albedo = env_top_dust(albedo, wn.y, 0.30);
	albedo = env_cool_shadow_tint(albedo, wn, key_dir, shadow_cool_tint, 0.42);

	ALBEDO = albedo;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), nrm_sample, fade);
	NORMAL_MAP_DEPTH = normal_depth * fade;
	ROUGHNESS = clamp(mix(0.92, mix(0.76, 0.97, rough_val), fade), 0.72, 0.98);
	METALLIC = 0.0;
	SPECULAR = 0.18;
}
"""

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


static func tex_cloud_stone_albedo() -> Texture2D:
	return _tex(TEX_CLOUD_STONE_ALBEDO)


static func tex_aerial_deck_albedo() -> Texture2D:
	return _tex(TEX_AERIAL_DECK_ALBEDO)


static func island_material() -> ShaderMaterial:
	if _pieces.has("__island_mat"):
		return _pieces["__island_mat"] as ShaderMaterial
	var shader: Shader = _pieces.get("__island_shader") as Shader
	if shader == null:
		shader = Shader.new()
		shader.code = ISLAND_SHADER_CODE
		_pieces["__island_shader"] = shader
	var mat := ShaderMaterial.new()
	mat.shader = shader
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


static func for_piece(file: String, source: Material) -> Material:
	if not (source is BaseMaterial3D) or file == "prop_lamp_glass.glb":
		return source
	var is_prop := file.begins_with("prop_")
	var is_sail := file == "prop_sail.glb"
	var is_deck := file in DECK_PIECES
	var is_stone := file in STONE_PIECES
	if not (is_prop or is_deck or is_stone):
		return source
	var key := "%d:%s" % [source.get_instance_id(), file]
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
			finish.roughness = clampf(finish.roughness, 0.44, 0.84)
			finish.metallic = maxf(finish.metallic, 0.22)
			finish.albedo_color = finish.albedo_color.lerp(Color(1.24, 1.26, 1.28), 0.55)
			_apply_pbr(finish, TEX_AERIAL_DECK_ALBEDO, TEX_AERIAL_DECK_NORMAL, TEX_AERIAL_DECK_ROUGHNESS, 0.24, 0.92, true)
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
		var stone_nrm := _tex(TEX_CLOUD_STONE_NORMAL)
		if stone_nrm != null:
			material.normal_enabled = true
			material.normal_texture = stone_nrm
			material.normal_scale = 0.45
			material.uv1_triplanar = true
			material.uv1_scale = Vector3(0.03, 0.03, 0.03)
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mesh.surface_set_material(surface, material)
	return mesh
