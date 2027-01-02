shader_type spatial;
render_mode diffuse_burley;
#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform vec4 base_color : source_color;
instance uniform vec3 half_extents = vec3(1.0);
// 0 concrete, 1 painted iron beam/barrier, 2 shutter, 3 recess.
uniform int role_kind = 1;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 local_at;
varying vec3 local_nrm;
varying vec3 w_pos;
varying vec3 w_nrm;

void vertex() {
	local_at = VERTEX;
	local_nrm = NORMAL;
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 wp = w_pos;
	vec3 wn = normalize(w_nrm);
	vec3 lw = pow(abs(local_nrm), vec3(5.0));
	lw /= max(lw.x + lw.y + lw.z, 0.0001);
	vec3 an = abs(wn);
	bool dom_y = an.y >= an.x && an.y >= an.z;
	bool dom_x = !dom_y && an.x >= an.z;
	vec2 plane = dom_y ? wp.xz : (dom_x ? wp.zy : wp.xy);
	float inv_tile = role_kind == 0 ? (1.0 / 6.0) : (1.0 / 3.8);
	vec2 uv = plane * inv_tile;

	vec3 tex_alb = texture(albedo_tex, uv).rgb;
	float tex_r = texture(rough_tex, uv).r;
	float bump_fade = env_footprint_fade(wp, 0.35, 0.25, 1.3);
	vec3 wn_lit = wn;
	if (bump_fade > 0.04) {
		vec3 nm = texture(normal_tex, uv).xyz * 2.0 - 1.0;
		vec3 bump;
		if (dom_y) {
			bump = vec3(nm.x, 0.0, nm.y * (wn.y >= 0.0 ? 1.0 : -1.0));
		} else if (dom_x) {
			bump = vec3(0.0, nm.y, nm.x * (wn.x >= 0.0 ? 1.0 : -1.0));
		} else {
			bump = vec3(nm.x * (wn.z >= 0.0 ? 1.0 : -1.0), nm.y, 0.0);
		}
		wn_lit = normalize(wn + bump * (0.34 * bump_fade));
		NORMAL = normalize((VIEW_MATRIX * vec4(wn_lit, 0.0)).xyz);
	}

	// Structural edge frame & bolted corner gusset bands around box edges so barriers read as framed steel beams!
	vec3 edges = max(half_extents - abs(local_at), vec3(0.0));
	float edge_d = dot(lw, vec3(min(edges.y, edges.z), min(edges.x, edges.z), min(edges.x, edges.y)));
	float corner_d = dot(lw, vec3(max(edges.y, edges.z), max(edges.x, edges.z), max(edges.x, edges.y)));
	float flange_w = clamp(min(half_extents.x, min(half_extents.y, half_extents.z)) * 0.26, 0.14, 0.45);
	float flange = 1.0 - smoothstep(flange_w * 0.72, flange_w * 1.08, edge_d);
	float gusset = (1.0 - smoothstep(flange_w * 1.4, flange_w * 1.7, corner_d)) * flange;

	vec3 base = base_color.rgb * COLOR.rgb;
	vec3 col = base * mix(vec3(0.95), tex_alb * 1.24, 0.85);
	vec3 flange_col = mix(col * 0.76, vec3(0.24, 0.22, 0.20), role_kind == 0 ? 0.18 : 0.36);
	col = mix(col, flange_col, flange * 0.78);
	col = mix(col, vec3(0.32, 0.24, 0.18), gusset * 0.42);
	float around = env_luma(textureLod(albedo_tex, uv, 5.0).rgb);
	float low = smoothstep(0.02, 0.35, (around - env_luma(tex_alb)) / max(around, 0.02));
	col = env_top_dust(col, wn.y, 0.55 * low);

	ALBEDO = col;
	ROUGHNESS = clamp((role_kind == 0 ? 0.92 : 0.78) * mix(0.75, 1.12, tex_r), 0.36, 0.98);
	METALLIC = role_kind == 0 ? 0.0 : mix(0.24, 0.44, flange);
	AO = clamp(1.0 - flange * 0.10, 0.52, 1.0);
	AO_LIGHT_AFFECT = 0.34;
}
