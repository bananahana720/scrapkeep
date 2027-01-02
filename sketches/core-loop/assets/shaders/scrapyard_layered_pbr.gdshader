shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Unified multi-layer PBR shader for Scrapkeep procedural setpieces and arenas.
// Fine grain, stains, paint flaking, and slope relief come from the two shared
// tiles via surface_wear.gdshaderinc. Blends four layers: salvaged painted metal
// -> chipped bare metallic steel -> crevice rust/oxidation -> world-space
// ground-proximity dust and grime.

#include "res://assets/shaders/scrapyard_pbr_layers.gdshaderinc"

group_uniforms salvage_paint;
uniform vec3 u_paint_albedo : source_color = vec3(0.24, 0.35, 0.34);
uniform vec3 u_paint_secondary : source_color = vec3(0.32, 0.37, 0.41);
uniform float u_paint_roughness : hint_range(0.30, 0.92) = 0.58;
uniform float u_paint_metallic : hint_range(0.0, 0.35) = 0.08;

group_uniforms bare_steel_wear;
uniform vec3 u_steel_albedo : source_color = vec3(0.48, 0.50, 0.49);
uniform float u_steel_roughness : hint_range(0.14, 0.68) = 0.38;
uniform float u_steel_metallic : hint_range(0.20, 0.90) = 0.46;
uniform float u_edge_wear_amount : hint_range(0.0, 1.0) = 0.68;
uniform float u_chip_sharpness : hint_range(0.2, 0.95) = 0.62;

group_uniforms crevice_oxidation;
uniform vec3 u_rust_albedo : source_color = vec3(0.33, 0.19, 0.13);
uniform float u_rust_roughness : hint_range(0.65, 0.98) = 0.91;
uniform float u_rust_amount : hint_range(0.0, 1.0) = 0.58;
uniform float u_cavity_ao_strength : hint_range(0.0, 0.85) = 0.52;

group_uniforms ground_weathering;
uniform vec3 u_dust_albedo : source_color = vec3(0.44, 0.40, 0.35);
uniform vec3 u_grime_albedo : source_color = vec3(0.18, 0.19, 0.18);
uniform float u_ground_y = 0.0;
uniform float u_dust_height : hint_range(0.2, 5.0) = 1.35;
uniform float u_dust_amount : hint_range(0.0, 1.0) = 0.62;

group_uniforms projection_and_readability;
uniform float u_triplanar_scale : hint_range(0.08, 2.5) = 0.42;
uniform float u_triplanar_sharpness : hint_range(1.0, 12.0) = 5.0;
uniform float u_normal_strength : hint_range(0.0, 1.5) = 0.42;
uniform float u_panel_seam_scale : hint_range(0.2, 3.0) = 0.85;
uniform float u_panel_seam_strength : hint_range(0.0, 0.8) = 0.12;
uniform float u_value_min : hint_range(0.10, 0.40) = 0.18;
uniform float u_value_max : hint_range(0.35, 0.72) = 0.54;
uniform float u_saturation_cap : hint_range(0.0, 0.50) = 0.28;
uniform float u_base_specular : hint_range(0.20, 0.85) = 0.50;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_raw_color;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_raw_color = COLOR;
}

void fragment() {
	vec3 world_n = normalize(v_world_normal);
	vec3 weights = scrap_triplanar_weights(world_n, u_triplanar_sharpness);
	vec4 attr = scrap_decode_vcolor(v_raw_color);
	float v_edge = attr.r;
	float v_cavity = attr.g;
	float v_tint = attr.b;
	float v_bare = attr.a;

	Wear s = surface_wear(v_world_pos * max(u_triplanar_scale * 2.2, 0.25), world_n);
	float cloud = s.far.x - 0.5;
	float patch_ = s.near.x - 0.5;
	float grit = (s.near.y - 0.5) * s.fine;
	float up = smoothstep(0.50, 0.95, world_n.y);
	float wall = 1.0 - smoothstep(0.30, 0.75, abs(world_n.y));

	vec4 seam_fg = scrap_panel_seams(v_world_pos, weights, u_panel_seam_scale);
	vec2 curv = scrap_curvature(world_n, v_world_pos);
	float seam_mask = seam_fg.x * u_panel_seam_strength * s.fine * (1.0 - smoothstep(0.08, 0.35, curv.x));

	// Layer 1: Base salvaged painted metal with subtle recessed seams and sun-chalked tops.
	float paint_blend = clamp(0.5 + cloud * 0.9 + (v_tint - 0.5) * 0.75, 0.0, 1.0);
	vec3 paint_col = mix(u_paint_albedo, u_paint_secondary, paint_blend);
	paint_col *= 1.0 + 0.24 * cloud + 0.14 * patch_ + 0.10 * grit;
	float paint_lum = scrap_luma(paint_col);
	paint_col = mix(paint_col, vec3(paint_lum * 1.10 + 0.012), up * 0.18);
	paint_col = mix(paint_col, u_grime_albedo, seam_mask * 0.65);

	vec3 layer_col = paint_col;
	float layer_rough = clamp(u_paint_roughness + 0.10 * patch_ + 0.08 * grit + seam_mask * 0.20, 0.30, 0.95);
	float layer_metal = u_paint_metallic;

	// Layer 2: Chipped edge wear exposing bare steel driven by geometry bevels, vertex masks, and shared tiles.
	float geom_edge = clamp(max(curv.x * 1.35 * s.fine, v_edge * 0.72), 0.0, 1.0);
	float let_go = u_edge_wear_amount * (0.015 + 0.10 * smoothstep(0.60, 0.95, s.far.w) + 0.48 * geom_edge);
	float soft = mix(0.10, 0.025, s.fine) * mix(1.35, 0.75, u_chip_sharpness);
	float chipped = wear_share(s.near.w, let_go, soft);
	float around = wear_share(s.near.w, let_go * 1.95, 0.11) * (1.0 - chipped);
	float bare_mask = clamp(max(chipped * smoothstep(0.04, 0.28, geom_edge + 0.12), v_bare * 0.82), 0.0, 1.0);
	vec3 steel_col = u_steel_albedo * (0.86 + 0.28 * s.near.z);

	layer_col = mix(layer_col, steel_col, bare_mask);
	layer_rough = mix(layer_rough, clamp(u_steel_roughness + 0.12 * (0.5 - s.near.z), 0.22, 0.62), bare_mask);
	layer_metal = mix(layer_metal, u_steel_metallic, bare_mask);

	// Layer 3: Crevice rust and oxidation from concavity, vertex AO, flaking halos, and rain runoff.
	float rain = wall * smoothstep(0.58, 0.94, s.far.z * 0.72 + s.near.z * 0.28) * 0.48;
	float crevice_driver = clamp(max(curv.y * 1.25, v_cavity) + around * 0.65 + seam_mask * 0.70 + rain, 0.0, 1.0);
	float rust_field = smoothstep(0.28, 0.76, s.far.x * 0.55 + s.near.x * 0.45);
	float rust_mask = clamp(crevice_driver * rust_field * u_rust_amount * 1.45, 0.0, 1.0);
	rust_mask *= mix(1.0, 0.35, bare_mask * (1.0 - v_cavity));
	vec3 rust_col = u_rust_albedo * (0.80 + 0.38 * s.near.y);

	layer_col = mix(layer_col, rust_col, rust_mask);
	layer_rough = mix(layer_rough, clamp(u_rust_roughness + 0.08 * (0.5 - s.near.x), 0.65, 0.98), rust_mask);
	layer_metal = mix(layer_metal, 0.04, rust_mask);

	// Keep all surfaces in a calm readability band with bounded metallic headroom.
	vec3 calm_col = scrap_compress_readability(layer_col, u_value_min, u_value_max, u_saturation_cap);
	vec3 capped_bare = scrap_compress_readability(layer_col, u_value_min, min(u_value_max + 0.08, 0.60), u_saturation_cap);
	layer_col = mix(calm_col, capped_bare, bare_mask * 0.45);

	// Layer 4: World-space ground-proximity contact grime skirt and wind-blown yard dust.
	float h_above = max(0.0, v_world_pos.y - u_ground_y);
	float splash = (1.0 - smoothstep(0.0, 0.38 + 0.55 * s.far.x, h_above)) * 0.68;
	float dust_band = (1.0 - smoothstep(0.05, max(u_dust_height, 0.2), h_above)) * (0.55 + 0.45 * s.near.x);
	float up_settle = up * smoothstep(0.20, 0.95, s.far.x * 0.6 + s.near.x * 0.4) * 0.34;
	float seat = 1.0 - smoothstep(0.0, 0.20, h_above);
	float dust_mask = clamp((dust_band + up_settle) * u_dust_amount * (0.68 + 0.32 * s.far.x), 0.0, 0.80);
	float grime_mask = clamp(splash * 0.72 + seat * 0.28 + v_cavity * 0.22, 0.0, 0.78);

	layer_col = mix(layer_col, u_dust_albedo, dust_mask * 0.66);
	layer_col = mix(layer_col, u_grime_albedo, grime_mask * 0.52);
	layer_rough = mix(layer_rough, 0.94, clamp(dust_mask * 0.82 + grime_mask * 0.48, 0.0, 1.0));
	layer_metal *= (1.0 - dust_mask * 0.72) * (1.0 - grime_mask * 0.52);

	vec3 slope = s.grit * (0.24 + 0.55 * rust_mask + 0.35 * bare_mask) + s.strokes * (0.16 * bare_mask) + seam_fg.yzw * (0.12 * u_panel_seam_strength * s.fine);
	NORMAL = scrap_apply_world_slope_normal(world_n, slope, VIEW_MATRIX, u_normal_strength);

	float ao = 1.0 - clamp(v_cavity * u_cavity_ao_strength + curv.y * 0.28 + grime_mask * 0.34 + seam_mask * 0.30, 0.0, 0.82);
	ALBEDO = layer_col;
	ROUGHNESS = clamp(layer_rough + 0.08 * (1.0 - s.fine), 0.20, 0.98);
	METALLIC = clamp(layer_metal, 0.0, 1.0);
	SPECULAR = u_base_specular;
	AO = clamp(ao, 0.18, 1.0);
	AO_LIGHT_AFFECT = 0.58;
}
