shader_type spatial;
render_mode diffuse_burley;
#include "res://assets/shaders/env_weathering.gdshaderinc"
// The sinkhole's cinder floor (contraptions.gd _build_cinder): fractured volcanic basalt slag crust over
// molten amber-gold fissures that smoulder calmly at rest (glow=0) and blaze across stepped hand-painted
// fracture networks as dwell grace runs out (glow=1), staying strictly warm gold-amber (distinct from HAZARD red).

uniform float glow : hint_range(0.0, 1.0) = 0.0;
uniform vec3 grit_dark : source_color = vec3(0.085, 0.095, 0.105);
uniform vec3 grit_light : source_color = vec3(0.24, 0.22, 0.195);
uniform vec3 ember : source_color = vec3(0.98, 0.70, 0.14);
uniform vec3 ember_rim : source_color = vec3(0.86, 0.48, 0.04);
uniform vec3 ember_core : source_color = vec3(1.0, 0.86, 0.30);
uniform sampler2D tex_grain : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float tile_grain = 3.2;
uniform float smoulder = 0.24;
uniform float blaze = 5.4;

vec2 h22(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}
float h12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float vn2(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h12(c), h12(c + vec2(1, 0)), f.x), mix(h12(c + vec2(0, 1)), h12(c + vec2(1, 1)), f.x), f.y);
}

// Returns vec2(voronoi_border_distance, cell_hash) for jagged basalt crust plates.
vec2 voronoi_fracture(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	vec2 mg = vec2(0.0);
	vec2 mr = vec2(0.0);
	float md = 8.0;
	float cid = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = h22(n + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
				cid = h12(n + g);
			}
		}
	}
	float edge_d = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 o = h22(n + g);
			vec2 r = g + o - f;
			if (dot(mr - r, mr - r) > 0.0001) {
				edge_d = min(edge_d, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}
	return vec2(edge_d, cid);
}

varying vec3 surface_at;
void vertex() {
	vec3 lifted = VERTEX + vec3(0.0, 0.10, 0.0);
	VERTEX = lifted;
	surface_at = (MODEL_MATRIX * vec4(lifted, 1.0)).xyz;
}
void fragment() {
	vec2 p = surface_at.xz;
	float aa_fade = env_footprint_fade(surface_at, 0.85, 0.24, 1.20);
	float g_lvl = clamp(glow, 0.0, 1.0);

	// Noise-warped basalt crust plates with stepped gouache shading
	vec2 warp = (vec2(vn2(p * 0.55), vn2(p * 0.55 + vec2(7.3, 4.1))) - 0.5) * 0.65;
	vec2 v_main = voronoi_fracture((p + warp) * 0.44);
	vec2 v_sub = voronoi_fracture((p + warp * 0.45) * 1.05 + vec2(3.7, 8.2));

	float grain_a = dot(texture(tex_grain, p / tile_grain).rgb, vec3(0.3, 0.59, 0.11));
	float grain_b = dot(texture(tex_grain, p / (tile_grain * 1.41) + vec2(0.41, 0.27)).rgb, vec3(0.3, 0.59, 0.11));
	float grain = mix(grain_a, grain_b, 0.5);
	float plate_val = clamp(v_main.y * 0.45 + grain * 0.55 + vn2(p * 1.9) * 0.2 - 0.1, 0.0, 1.0);
	// Stepped 4-band gouache rock tone for bold Arcane/Borderlands basalt plates
	float stepped = mix(plate_val, floor(plate_val * 4.0) / 3.0, 0.55);
	vec3 crust = mix(grit_dark, grit_light, stepped);

	// Crisp dark hand-inked bevel flanking each volcanic crack
	float ink_ring = (1.0 - smoothstep(0.05, 0.17, v_main.x)) * aa_fade;
	crust = env_apply_ink_seam(crust, vec3(0.025, 0.03, 0.038), ink_ring * 0.82);

	// Two-tier molten amber-gold fractures: calm dark basalt crust at glow=0, blazing branching veins at glow->1
	float main_w = mix(0.036, 0.165, g_lvl);
	float fw_m = max(fwidth(v_main.x), 0.004);
	float primary_crack = 1.0 - smoothstep(main_w * 0.35, main_w + fw_m * 1.4, v_main.x);
	float primary_core = 1.0 - smoothstep(main_w * 0.08, main_w * 0.50 + fw_m, v_main.x);

	float sub_open = smoothstep(0.12, 0.78, g_lvl);
	float sub_w = mix(0.020, 0.105, sub_open);
	float fw_s = max(fwidth(v_sub.x), 0.004);
	float sub_crack = (1.0 - smoothstep(sub_w * 0.25, sub_w + fw_s * 1.5, v_sub.x)) * sub_open * aa_fade;

	float vein_gate = smoothstep(0.28, 0.72, vn2(p * 0.24 + vec2(9.0, 1.4)) + g_lvl * 0.62);
	float crack_mask = clamp(max(primary_crack * vein_gate, sub_crack * 0.90), 0.0, 1.0);
	float core_mask = clamp(primary_core * vein_gate + sub_crack * 0.50 * g_lvl, 0.0, 1.0);

	// Stepped hand-painted molten gold-amber gradient (strictly warm amber-gold, zero HAZARD red)
	float heat_band = mix(0.22, 1.0, g_lvl);
	vec3 molten_gold = mix(ember_rim, ember_core, smoothstep(0.20, 0.85, core_mask * 0.75 + heat_band * 0.45));
	// Tie gently to ember brightness only, never pulling hue toward red
	float ember_luma = clamp(dot(ember, vec3(0.3, 0.59, 0.11)) / 0.58, 0.85, 1.15);
	molten_gold *= ember_luma;

	float breath = 0.80 + 0.20 * sin(TIME * 2.0 + v_main.y * 6.28318);
	float heat_energy = smoulder * breath + blaze * (0.35 * g_lvl + 0.65 * g_lvl * g_lvl);
	// Warm golden rim heat-bleed onto cracked crust shoulders as glow escalates
	float shoulder = smoothstep(0.28, 0.05, v_main.x) * (1.0 - primary_crack) * g_lvl * aa_fade;

	ALBEDO = mix(crust, molten_gold * 0.78, crack_mask * 0.85);
	EMISSION = molten_gold * (crack_mask * heat_energy + shoulder * 0.55 * g_lvl) + ember_rim * (g_lvl * g_lvl * 0.18);
	ROUGHNESS = mix(0.95, 0.38, crack_mask * (0.4 + 0.6 * g_lvl));
}
