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
const TEX_ASH_SPAR_ALBEDO := "res://assets/textures/pbr/w3_ash_spar_albedo.png"
const TEX_ASH_SPAR_NORMAL := "res://assets/textures/pbr/w3_ash_spar_normal.png"
const TEX_ASH_SPAR_ROUGHNESS := "res://assets/textures/pbr/w3_ash_spar_roughness.png"
const TEX_ASH_BEAM_ALBEDO := "res://assets/textures/pbr/w3_ash_beam_albedo.png"
const TEX_ASH_BEAM_NORMAL := "res://assets/textures/pbr/w3_ash_beam_normal.png"
const TEX_ASH_BEAM_ROUGHNESS := "res://assets/textures/pbr/w3_ash_beam_roughness.png"
const TEX_CAST_BRONZE_ALBEDO := "res://assets/textures/pbr/w3_cast_bronze_albedo.png"
const TEX_CAST_BRONZE_NORMAL := "res://assets/textures/pbr/w3_cast_bronze_normal.png"
const TEX_CAST_BRONZE_ROUGHNESS := "res://assets/textures/pbr/w3_cast_bronze_roughness.png"
const TEX_TARRED_ROPE_ALBEDO := "res://assets/textures/pbr/w3_tarred_rope_albedo.png"
const TEX_TARRED_ROPE_NORMAL := "res://assets/textures/pbr/w3_tarred_rope_normal.png"
const TEX_TARRED_ROPE_ROUGHNESS := "res://assets/textures/pbr/w3_tarred_rope_roughness.png"

const NEEDLE_LIGHTNING_SHADER_CODE := """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 core_color : source_color = vec3(0.86, 0.85, 0.94);
uniform vec3 edge_color : source_color = vec3(0.56, 0.20, 0.98);
uniform float core_energy = 1.45;
uniform float edge_energy = 4.6;

void fragment() {
	float fresnel = pow(1.0 - max(dot(normalize(NORMAL), normalize(VIEW)), 0.0), 1.45);
	float rim = smoothstep(0.08, 0.64, fresnel);
	vec3 col = mix(core_color, edge_color, rim);
	ALBEDO = col;
	EMISSION = mix(core_color * core_energy, edge_color * edge_energy, rim);
	ROUGHNESS = 0.16;
	METALLIC = 0.0;
}
"""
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
uniform float uv_scale = 0.095;
uniform float detail_strength = 0.82;
uniform float normal_depth = 1.05;
uniform vec3 shadow_cool_tint : source_color = vec3(0.18, 0.42, 0.72);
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
	vec3 w = pow(abs(wn), vec3(5.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 p = world_pos * uv_scale;

	float fade = env_footprint_fade(world_pos, uv_scale, 0.25, 1.15);
	vec3 tex_col = tri_sample(stone_albedo, p, w);
	float rough_val = tri_sample(stone_roughness, p, w).r;
	vec3 nrm_sample = tri_sample(stone_normal, p, w);

	// Shift warm clay vertex tints toward NB3's cool weathered pale cream-limestone grounded in cerulean shadows.
	float luma = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	vec3 limestone_cap = vec3(0.92, 0.90, 0.84) * mix(0.74, 1.14, smoothstep(0.12, 0.78, luma));
	vec3 fluted_wall = vec3(0.77, 0.36, 0.19) * mix(0.48, 1.04, smoothstep(0.08, 0.72, luma));
	vec3 base_stone = mix(fluted_wall, limestone_cap, smoothstep(0.38, 0.78, wn.y));
	vec3 albedo = mix(COLOR.rgb, base_stone, 0.64);
	albedo *= mix(vec3(1.0), clamp(tex_col * 1.16, vec3(0.38), vec3(1.22)), detail_strength * fade);

	float side_mask = 1.0 - smoothstep(0.45, 0.82, abs(wn.y));
	float horiz_u = world_pos.x * 0.032 + world_pos.z * 0.028;
	float strata = env_ink_seam_mask(vec2(horiz_u, world_pos.y * 0.24), 0.048, 0.17, 0.68) * side_mask;
	float deep_ledge = env_ink_seam_mask(vec2(horiz_u * 0.6, world_pos.y * 0.085), 0.036, 0.11, 0.78) * side_mask;
	albedo = env_apply_ink_seam(albedo, vec3(0.10, 0.16, 0.25), clamp(strata * 0.52 + deep_ledge * 0.42, 0.0, 0.78));
	albedo = env_top_dust(albedo, wn.y, 0.36);
	albedo = env_cool_shadow_tint(albedo, wn, key_dir, shadow_cool_tint, 0.60);

	ALBEDO = albedo;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), nrm_sample, fade);
	NORMAL_MAP_DEPTH = normal_depth * fade;
	ROUGHNESS = clamp(mix(0.92, mix(0.76, 0.97, rough_val), fade), 0.72, 0.98);
	METALLIC = 0.0;
	SPECULAR = 0.18;
}
"""

const CATCH_FLOOR_SHADER_CODE := """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform sampler2D floor_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_roughness : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D deck_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec4 stone_tint : source_color = vec4(0.84, 0.82, 0.75, 1.0);
uniform vec4 cord_tint : source_color = vec4(0.82, 0.77, 0.65, 1.0);
uniform vec4 deck_tint : source_color = vec4(0.24, 0.34, 0.42, 1.0);
uniform float net_height = 10.0;
uniform float net_pitch = 4.0;
uniform float uv_scale = 0.092;
uniform vec3 shadow_cool_tint : source_color = vec3(0.18, 0.42, 0.72);
uniform vec3 key_dir = vec3(0.38, 0.68, -0.62);

varying vec3 local_at;
varying vec3 local_normal;
varying vec3 world_pos;
varying vec3 world_nrm;

vec3 tri_sample(sampler2D tex, vec3 p, vec3 w) {
	vec3 sx = texture(tex, p.zy).rgb;
	vec3 sy = texture(tex, p.xz).rgb;
	vec3 sz = texture(tex, p.xy).rgb;
	return sx * w.x + sy * w.y + sz * w.z;
}

void vertex() {
	local_at = VERTEX;
	local_normal = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(world_nrm);
	vec3 w = pow(abs(wn), vec3(5.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 p = world_pos * uv_scale;

	float stone_fade = env_footprint_fade(world_pos, uv_scale, 0.25, 1.15);
	vec3 stone_tex = tri_sample(stone_albedo, p, w);
	vec3 stone_nrm = tri_sample(stone_normal, p, w);
	float stone_rgh = tri_sample(stone_roughness, p, w).r;

	// Bolt-free horizontal carved pale cream-limestone cliff strata with crisp ink bedding seams & cool cerulean shadows.
	float side_mask = 1.0 - smoothstep(0.45, 0.85, abs(wn.y));
	vec3 cliff_base = mix(vec3(0.76, 0.80, 0.81), vec3(0.93, 0.90, 0.83), smoothstep(0.35, 0.82, wn.y));
	vec3 stone = mix(stone_tint.rgb, cliff_base, 0.66) * mix(vec3(1.0), clamp(stone_tex * 1.18, vec3(0.38), vec3(1.24)), 0.84 * stone_fade);
	float horiz_u = world_pos.x * 0.030 + world_pos.z * 0.026;
	float strata = env_ink_seam_mask(vec2(horiz_u, world_pos.y * 0.24), 0.050, 0.16, 0.70) * side_mask;
	float ledge = env_ink_seam_mask(vec2(horiz_u * 0.5, world_pos.y * 0.088), 0.038, 0.11, 0.78) * side_mask;
	float crack = env_ink_seam_mask(vec2(world_pos.y * 0.04, horiz_u * 3.4), 0.026, 0.08, 0.76) * side_mask * 0.30;
	stone = env_apply_ink_seam(stone, vec3(0.10, 0.16, 0.26), clamp(strata * 0.56 + ledge * 0.44 + crack, 0.0, 0.80));
	stone = env_top_dust(stone, wn.y, 0.34);
	stone = env_cool_shadow_tint(stone, wn, key_dir, shadow_cool_tint, 0.62);

	vec2 cell = local_at.xz / net_pitch;
	vec2 width = max(fwidth(cell), vec2(0.0001));
	vec2 edge = abs(fract(cell + 0.5) - 0.5);
	float resolved = 1.0 - smoothstep(0.16, 0.48, max(width.x, width.y));
	float catch_floor = (1.0 - smoothstep(net_height + 0.01, net_height + 0.10, local_at.y)) * smoothstep(0.9, 0.99, local_normal.y);
	float rope = min(edge.x, edge.y);
	if (catch_floor > 0.5 && rope * resolved > 0.12) { discard; }
	float over = mod(floor(cell.x + 0.5) + floor(cell.y + 0.5), 2.0);
	float strand = mix(cell.x, cell.y, step(edge.x, edge.y));
	float braid = sin(31.416 * (strand + rope * 0.52)) * resolved;
	float weave = 1.0 - smoothstep(0.02, 0.12, rope);
	float crossing = mix(edge.x, edge.y, over);
	vec3 steel = mix(deck_tint.rgb, cord_tint.rgb, 0.35 + 0.45 * weave + 0.1 * braid);
	vec3 net = steel * mix(0.75, 1.0, smoothstep(0.0, 0.19, crossing));
	ALBEDO = mix(stone, net, catch_floor);
	NORMAL_MAP = mix(mix(vec3(0.5, 0.5, 1.0), stone_nrm, stone_fade), vec3(0.5, 0.5, 1.0), catch_floor);
	NORMAL_MAP_DEPTH = mix(1.05 * stone_fade, 0.0, catch_floor);
	ROUGHNESS = mix(clamp(mix(0.92, mix(0.76, 0.97, stone_rgh), stone_fade), 0.72, 0.98), mix(0.58, 0.32, weave), catch_floor);
	METALLIC = mix(0.0, 0.72, catch_floor);
	SPECULAR = mix(0.18, 0.28, catch_floor);
}
"""

const THERMAL_AIR_SHADER_CODE := """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D wind_ribbon_map : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 ivory_tint : source_color = vec3(1.0, 0.985, 0.93);
uniform vec3 sky_tint : source_color = vec3(0.74, 0.90, 0.98);
uniform float swirl_speed = 0.44;
uniform float column_height = 40.0;

varying vec3 local_pos;
varying float rise_t;

void vertex() {
	float h = clamp(VERTEX.y / max(column_height, 0.01), 0.0, 1.0);
	// Gentle breathing helical flare so the vortex widens gracefully aloft without clipping bounds.
	float flare = mix(0.68, 1.04, pow(h, 0.72));
	float sway = sin(h * 6.283185 - TIME * 1.65) * 0.28 * h;
	vec3 v = VERTEX;
	v.x = v.x * flare + sway;
	v.z = v.z * flare + cos(h * 5.0 - TIME * 1.4) * 0.22 * h;
	VERTEX = v;
	local_pos = v;
	rise_t = h;
}

void fragment() {
	float ang = atan(local_pos.z, local_pos.x) / 6.2831853 + 0.5;
	float h = clamp(rise_t, 0.0, 1.0);

	// Three counter-phased sweeping calligraphic helical wind-ribbon streams matching NB3's painterly updraft plumes.
	float helix1 = fract(ang * 2.0 - h * 2.55 + TIME * swirl_speed);
	float band1 = smoothstep(0.12, 0.34, helix1) * (1.0 - smoothstep(0.46, 0.72, helix1));
	float brush1 = texture(wind_ribbon_map, vec2(ang * 2.0 - h * 1.6 + TIME * 0.22, h * 2.4 - TIME * 0.55)).r;
	float rib1 = band1 * smoothstep(0.08, 0.62, brush1);

	float helix2 = fract(ang * 3.0 - h * 3.85 + TIME * (swirl_speed * 1.38) + 0.37);
	float band2 = smoothstep(0.18, 0.38, helix2) * (1.0 - smoothstep(0.48, 0.68, helix2));
	float brush2 = texture(wind_ribbon_map, vec2(ang * 3.0 - h * 2.2 + TIME * 0.30 + 0.5, h * 3.1 - TIME * 0.72)).r;
	float rib2 = band2 * smoothstep(0.14, 0.68, brush2) * 0.82;

	float helix3 = fract(ang * 1.0 - h * 1.35 + TIME * (swirl_speed * 0.65) + 0.15);
	float band3 = smoothstep(0.05, 0.36, helix3) * (1.0 - smoothstep(0.54, 0.88, helix3));
	float veil = band3 * 0.22;

	// Swirling base mist collar lifting off the steel vent + grazing Fresnel curl silhouette.
	float base_mist = smoothstep(0.0, 0.04, h) * (1.0 - smoothstep(0.08, 0.26, h)) * (0.34 + 0.30 * brush1);
	float fresnel = mix(0.42, 1.0, pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.15));
	float v_fade = smoothstep(0.0, 0.035, h) * (1.0 - smoothstep(0.76, 1.0, h));

	float stroke = clamp((rib1 * 0.92 + rib2 * 0.75 + veil + base_mist) * fresnel, 0.0, 1.0);
	vec3 col = mix(sky_tint, ivory_tint, clamp(0.52 + rib1 * 0.45 + base_mist * 0.35, 0.0, 1.0));
	ALBEDO = col * mix(0.95, 1.18, clamp(rib1 + rib2 * 0.5, 0.0, 1.0));
	ALPHA = clamp(stroke * 0.78 * v_fade, 0.0, 0.80);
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


static func catch_floor_material(net_height: float = 10.0, net_pitch: float = 4.0) -> ShaderMaterial:
	var key := "__catch_mat:%.2f:%.2f" % [net_height, net_pitch]
	if _pieces.has(key):
		return _pieces[key] as ShaderMaterial
	var shader: Shader = _pieces.get("__catch_shader") as Shader
	if shader == null:
		shader = Shader.new()
		shader.code = CATCH_FLOOR_SHADER_CODE
		_pieces["__catch_shader"] = shader
	var mat := ShaderMaterial.new()
	mat.shader = shader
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
	var shader: Shader = _pieces.get("__thermal_air_shader") as Shader
	if shader == null:
		shader = Shader.new()
		shader.code = THERMAL_AIR_SHADER_CODE
		_pieces["__thermal_air_shader"] = shader
	var mat := ShaderMaterial.new()
	mat.shader = shader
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


# Sailcloth hung over a tall wall. The cloth is laid out in metres of the world, so a wall of stretched boxes still
# shows its weave and seams at the size of the deck's own cloth.
static func hung_sailcloth() -> StandardMaterial3D:
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.78, 0.74, 0.72)
	cloth.roughness = 0.92
	cloth.metallic_specular = 0.12
	_apply_pbr(cloth, TEX_SAILCLOTH_ALBEDO, TEX_SAILCLOTH_NORMAL, TEX_SAILCLOTH_ROUGHNESS, 0.1, 0.65, true)
	cloth.uv1_world_triplanar = true
	return cloth


# Aerial deck plates for a floor whose UVs are already laid in metres.
static func park_surface(mesh_name: String, source: BaseMaterial3D) -> Material:
	if mesh_name == "net_deck":
		return catch_floor_material(0.0, 1.25)
	var rope := mesh_name.begins_with("net_deck")
	if not rope and mesh_name not in ["windward_mesa", "leeward_mesa", "sunwheel_bend"] \
			and not mesh_name.begins_with("mesa_lip_kicker") and not mesh_name.begins_with("mesa_shelf_edge") \
			and not mesh_name.begins_with("landmark_sky_island") and not mesh_name.begins_with("landmark_spire"):
		return source
	var cliff := mesh_name.begins_with("landmark_")
	var key := "park_net" if rope else ("park_cliff" if cliff else "park_stone")
	if not _pieces.has(key):
		var mat := source.duplicate() as BaseMaterial3D
		mat.uv1_world_triplanar = true
		if cliff:
			# Local mapping follows the hanging isle through a tilt. Stretch
			# the stone grain vertically down the exposed faces of both towers.
			mat.uv1_world_triplanar = false
			_apply_pbr(mat, TEX_CLOUD_STONE_ALBEDO, "res://assets/textures/pbr/nb3_sandstone_strata_normal.png", TEX_CLOUD_STONE_ROUGHNESS, 0.06, 1.18)
			mat.uv1_scale = Vector3(0.114, 0.026, 0.114)
			mat.albedo_color = Color(1.32, 0.91, 0.75)
		elif rope:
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


static func needle_lightning_material(live: bool) -> Material:
	var key := "__needle_live" if live else "__needle_dead"
	if _pieces.has(key):
		return _pieces[key] as Material
	if live:
		var sh := _pieces.get("__needle_shader") as Shader
		if sh == null:
			sh = Shader.new()
			sh.code = NEEDLE_LIGHTNING_SHADER_CODE
			_pieces["__needle_shader"] = sh
		var sm := ShaderMaterial.new()
		sm.shader = sh
		_pieces[key] = sm
		return sm
	var dead := StandardMaterial3D.new()
	dead.resource_name = "needle_dead_soot"
	dead.albedo_color = Color("1f1d1b")
	dead.roughness = 0.96
	dead.metallic = 0.0
	dead.emission_enabled = false
	_pieces[key] = dead
	return dead


static func needle_collar_material(live: bool) -> Material:
	var key := "__needle_collar_live" if live else "__needle_collar_dead"
	if _pieces.has(key):
		return _pieces[key] as Material
	var mat := StandardMaterial3D.new()
	mat.resource_name = "needle_collar_live" if live else "needle_collar_dead_soot"
	if live:
		mat.albedo_color = Color("b68d54")
		mat.roughness = 0.50
		mat.metallic = 0.64
	else:
		mat.albedo_color = Color("23201d")
		mat.roughness = 0.94
		mat.metallic = 0.08
	_pieces[key] = mat
	return mat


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
