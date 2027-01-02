#include "res://assets/shaders/env_weathering.gdshaderinc"

global uniform float water_flow_scale;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 tint_color : source_color = vec4(1.14, 1.12, 1.08, 1.0);
uniform float tile_metres = 7.5;
uniform float normal_strength = 0.85;
uniform float base_roughness = 0.92;
uniform float base_metallic = 0.0;
// 0 dam_concrete, 1 dam_landmark, 2 sluice_iron, 3 penstock_iron, 4 canyon_curb, 5 spillway_water,
// 6 brick_infill, 7 window_glass, 8 teal_paint, 9 hot_steel, 10 soot,
// 11 flat_paint, 14 timber, 15 mooring_rope,
// 16 canal_timber.
uniform int kind_id = 0;

varying vec3 w_pos;
varying vec3 w_nrm;
#ifdef RIDES_PIECE
varying vec3 t_pos;
varying vec3 t_nrm;
varying mat3 t_turn;
#endif

vec3 _sample_tri_rgb(sampler2D tex, vec3 p, vec3 w) {
	vec3 acc = vec3(0.0);
	if (w.x > 0.04) { acc += texture(tex, p.zy).rgb * w.x; }
	if (w.y > 0.04) { acc += texture(tex, p.xz).rgb * w.y; }
	if (w.z > 0.04) { acc += texture(tex, p.xy).rgb * w.z; }
	return acc;
}

float _sample_tri_r(sampler2D tex, vec3 p, vec3 w) {
	float acc = 0.0;
	if (w.x > 0.04) { acc += texture(tex, p.zy).r * w.x; }
	if (w.y > 0.04) { acc += texture(tex, p.xz).r * w.y; }
	if (w.z > 0.04) { acc += texture(tex, p.xy).r * w.z; }
	return acc;
}

vec3 _sample_tri_nrm_delta(sampler2D tex, vec3 p, vec3 w, vec3 sn) {
	vec3 acc = vec3(0.0);
	if (w.x > 0.04) {
		vec3 nx = texture(tex, p.zy).xyz * 2.0 - 1.0;
		acc += vec3(0.0, nx.y, nx.x * sn.x) * w.x;
	}
	if (w.y > 0.04) {
		vec3 ny = texture(tex, p.xz).xyz * 2.0 - 1.0;
		acc += vec3(ny.x, 0.0, ny.y * sn.y) * w.y;
	}
	if (w.z > 0.04) {
		vec3 nz = texture(tex, p.xy).xyz * 2.0 - 1.0;
		acc += vec3(nz.x * sn.z, nz.y, 0.0) * w.z;
	}
	return acc;
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
#ifdef RIDES_PIECE
	t_pos = VERTEX + float(INSTANCE_ID) * vec3(3.7, 0.0, 1.9);
	t_nrm = NORMAL;
	t_turn = MODEL_NORMAL_MATRIX;
#endif
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && (lens_cut(VERTEX, FRAGCOORD.xy) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) { discard; }
	vec3 wp = w_pos;
	vec3 wn = normalize(w_nrm);
#ifdef RIDES_PIECE
	vec3 tp = t_pos;
	vec3 tn = normalize(t_nrm);
#else
	vec3 tp = wp;
	vec3 tn = wn;
#endif
	vec3 an = abs(tn);
	vec3 w = pow(an, vec3(5.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 sn = vec3(tn.x >= 0.0 ? 1.0 : -1.0, tn.y >= 0.0 ? 1.0 : -1.0, tn.z >= 0.0 ? 1.0 : -1.0);
	vec2 plane = w.y > 0.5 ? tp.xz : (w.x > w.z ? tp.zy : tp.xy);
	float upright = clamp(1.0 - abs(wn.y), 0.0, 1.0);
	float inv_tile = 1.0 / max(tile_metres, 0.5);
	vec3 sp = tp * inv_tile;

	if (kind_id == 5) {
		float drift = TIME * max(water_flow_scale, 0.25) * 0.42;
		vec3 sp_a = sp + vec3(0.0, drift * 1.4, -drift);
		vec3 sp_b = sp * 1.65 + vec3(drift * 0.35, drift * 2.1, -drift * 1.35);
		vec3 water_a = _sample_tri_rgb(albedo_tex, sp_a, w);
		vec3 water_b = _sample_tri_rgb(albedo_tex, sp_b, w);
		vec3 col = mix(water_a, water_b, 0.42) * mix(vec3(1.0), COLOR.rgb, 0.35) * tint_color.rgb;
		float foam_ridge = smoothstep(0.58, 0.86, env_luma(water_a) * 0.65 + env_luma(water_b) * 0.55);
		col = mix(vec3(0.06, 0.30, 0.34), col, 0.78);
		col = mix(col, vec3(0.76, 0.90, 0.88), foam_ridge * 0.55);
		vec3 bump = _sample_tri_nrm_delta(normal_tex, sp_a, w, sn) * (normal_strength * 0.42);
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(wn + bump), 0.0)).xyz);
		ALBEDO = col;
		ROUGHNESS = clamp(mix(base_roughness, 0.52, foam_ridge), 0.18, 0.65);
		METALLIC = base_metallic;
		AO = 1.0;
	} else {
		vec3 tex_alb = _sample_tri_rgb(albedo_tex, sp, w);
		float tex_r = _sample_tri_r(rough_tex, sp, w);
		// Dust settles where the tile is darker than its surroundings: joints, checks, pits.
		float around = env_luma(textureLod(albedo_tex, plane * inv_tile, 5.0).rgb);
		float low = smoothstep(0.02, 0.35, (around - env_luma(tex_alb)) / max(around, 0.02));
		float bump_fade = env_footprint_fade(wp, inv_tile * 1.2, 0.25, 1.35);
		vec3 wn_lit = wn;
		if (bump_fade > 0.04) {
			vec3 bump = _sample_tri_nrm_delta(normal_tex, sp, w, sn) * (normal_strength * 0.34 * bump_fade);
#ifdef RIDES_PIECE
			bump = t_turn * bump;
#endif
			wn_lit = normalize(wn + bump);
			NORMAL = normalize((VIEW_MATRIX * vec4(wn_lit, 0.0)).xyz);
		}

		vec3 vc = COLOR.rgb;
		if (kind_id == 4) {
			vc = env_compress_midtone(vc, 0.16, 0.42, 0.14);
		}
		vec3 alb = vc * tex_alb * tint_color.rgb;
		float micro = env_micro_grain(tp, 1.6);
		float ao_val = 1.0;

		if (kind_id == 2 || kind_id == 3) {
			alb = env_top_dust(alb, wn.y, 0.55 * low);
		} else if (kind_id == 6) {
			// Powerhouse brick: the baked bond and mortar, times the vertex-colour tide line and batch.
			alb = env_top_dust(alb, wn.y, 0.60 * low);
			ao_val = clamp(0.88 + 0.12 * env_luma(tex_alb), 0.68, 1.0);
		} else if (kind_id == 7) {
			// Wired industrial window glass.
			alb = mix(alb, vec3(0.56, 0.68, 0.72), 0.22);
		} else if (kind_id == 8) {
			alb = env_top_dust(alb, wn.y, 0.50 * low);
			ao_val = clamp(0.90 + 0.10 * env_luma(tex_alb), 0.58, 1.0);
		} else if (kind_id == 9) {
			alb = env_top_dust(alb, wn.y, 0.45 * low);
		} else if (kind_id == 10 || kind_id == 11) {
			// Soot and flat paint: matte, no dust.
		} else if (kind_id == 14 || kind_id == 16) {
			// Timber. Wetness and water lines are painted on the pieces, never read from world height.
			alb = env_top_dust(alb, wn.y, 0.60 * low);
			ao_val = clamp(0.86 + 0.6 * env_luma(tex_alb), 0.70, 1.0);
		} else if (kind_id == 15) {
			// Pale dry 3-strand mooring rope: helical UV-mapped strands.
			alb = COLOR.rgb * texture(albedo_tex, UV).rgb * tint_color.rgb;
			tex_r = texture(rough_tex, UV).r;
			ao_val = clamp(0.82 + 0.18 * env_luma(alb), 0.58, 1.0);
		} else {
			// Concrete (0), landmark (1), canyon curb (4).
			alb = env_top_dust(alb, wn.y, 0.60 * low);
		}
		ALBEDO = alb * (0.96 + micro * 0.05);
		ROUGHNESS = clamp(base_roughness * mix(0.72, 1.12, tex_r), 0.36, 0.98);
		METALLIC = base_metallic;
		AO = ao_val;
		AO_LIGHT_AFFECT = 0.34;
	}
}
