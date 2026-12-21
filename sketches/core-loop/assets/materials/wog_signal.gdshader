shader_type spatial;
render_mode diffuse_burley;
#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform vec4 base_color : source_color;
uniform vec4 secondary_color : source_color;
uniform vec3 half_extents;
// 0 recessed lens, 1 directional safety paint, 2 copper/charcoal grate, 3 cracked castwork.
uniform int finish_kind = 0;
uniform float emission_energy = 0.0;

const vec3 W1_KEY_DIR = vec3(-0.48, 0.72, -0.50);
const vec3 W1_COOL_SHADOW = vec3(0.42, 0.56, 0.74);
const vec3 W1_INK = vec3(0.028, 0.034, 0.042);

varying vec3 local_at;
varying vec3 local_normal;
varying vec3 world_pos;
varying vec3 world_normal;

float groove(float at, float pitch, float width) {
	float d = abs(fract(at / pitch + 0.5) - 0.5) * pitch;
	return 1.0 - smoothstep(width, width + max(fwidth(at), 0.005), d);
}

void vertex() {
	local_at = VERTEX;
	local_normal = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 p = local_at;
	vec3 wp = world_pos;
	vec3 wn = normalize(world_normal);
	vec3 weights = pow(abs(local_normal), vec3(4.0));
	weights /= max(dot(weights, vec3(1.0)), 0.001);
	vec2 tri_plane = weights.y > 0.5 ? wp.xz : (weights.x > weights.z ? wp.zy : wp.xy);
	float micro = env_micro_grain(wp, 3.2);
	vec3 finish = base_color.rgb;
	float glow = 0.0;
	float ao_val = 1.0;

	if (finish_kind == 0) {
		// Dark seals frame each ancient seam. Chevron bands (V stripes, 0.5 m pitch) dim the glow so the
		// seam reads without its green: deuteranopes see uranium glass as brass (material_slots.gd).
		vec3 edges = max(half_extents - abs(p), vec3(0.0));
		float border = dot(weights, vec3(min(edges.y, edges.z), min(edges.x, edges.z), min(edges.x, edges.y)));
		float lens = smoothstep(0.015, 0.055, border);
		float chevron_fade = env_footprint_fade(wp, 2.0, 0.35, 1.25);
		float chevron = groove(p.y - abs(p.x + p.z) * 0.55, 0.5, 0.07) * chevron_fade;
		float bezel_seam = env_ink_seam_mask(tri_plane * 0.65, 0.055, 0.25, 0.95) * (1.0 - lens);
		vec3 bezel = env_cool_shadow_tint(secondary_color.rgb * (0.94 + micro * 0.06), wn, W1_KEY_DIR, W1_COOL_SHADOW, 0.42);
		bezel = env_apply_ink_seam(bezel, W1_INK, bezel_seam * 0.78);
		finish = mix(bezel, base_color.rgb * (0.95 - chevron * 0.4), lens);
		glow = lens * (1.0 - chevron * 0.55);
		ao_val = mix(0.84, 1.0, lens) * (1.0 - bezel_seam * 0.22);
		ROUGHNESS = mix(0.68, 0.32, lens);
		METALLIC = mix(0.24, 0.08, lens);
	} else if (finish_kind == 1) {
		// Broad diagonal amber/charcoal bands read as an industrial landing, never a checker,
		// with pixel-footprint fade so distant markings stay shimmer-free at 35+ m/s.
		float band_fade = env_footprint_fade(wp, 0.5, 0.35, 1.15);
		float line = p.x + p.z + p.y;
		float bands = mix(0.48, groove(line, 2.0, 0.48), band_fade);
		float seam = env_ink_seam_mask(tri_plane * 0.42, 0.048, 0.28, 1.05);
		float wear = 0.92 + micro * 0.07;
		finish = mix(base_color.rgb, secondary_color.rgb, bands) * wear;
		finish = env_top_dust(finish, wn.y, 0.28);
		finish = env_apply_ink_seam(finish, W1_INK, seam * 0.80);
		finish = env_cool_shadow_tint(finish, wn, W1_KEY_DIR, W1_COOL_SHADOW, 0.38);
		ao_val = 1.0 - seam * 0.24;
		ROUGHNESS = clamp(0.84 - micro * 0.06 + seam * 0.08, 0.68, 0.96);
		METALLIC = 0.16;
	} else if (finish_kind == 2) {
		// Bolted sluice floodgate iron grate: dissolves cleanly into mid-tone gunmetal before Nyquist aliasing.
		float grate_fade = env_footprint_fade(wp, 1.54, 0.32, 1.05);
		float raw_bars = max(groove(p.x, 0.65, 0.09), groove(p.z, 1.3, 0.09));
		float bars = mix(0.36, raw_bars, grate_fade);
		float seam = env_ink_seam_mask(tri_plane * 0.55, 0.052, 0.28, 1.0);
		finish = mix(secondary_color.rgb * 0.42, base_color.rgb * (0.94 + micro * 0.08), bars);
		finish = env_apply_ink_seam(finish, W1_INK, seam * 0.72);
		finish = env_cool_shadow_tint(finish, wn, W1_KEY_DIR, W1_COOL_SHADOW, 0.44);
		ao_val = mix(0.68, 1.0, bars) * (1.0 - seam * 0.20);
		ROUGHNESS = clamp(mix(0.94, 0.46, bars) + micro * 0.05, 0.38, 0.96);
		METALLIC = bars * 0.55;
	} else {
		// Poured concrete dam castwork and sandstone masonry with mineral runoff plumes and bold ink joints.
		float upright = 1.0 - abs(wn.y);
		float course_seam = env_ink_seam_mask(vec2(tri_plane.x * 0.42 + floor(tri_plane.y / 1.5) * 0.5, tri_plane.y / 1.5), 0.044, 0.28, 1.05);
		float mineral = groove(p.y + sin(p.x * 0.48) * 0.14, 3.2, 0.15) * env_footprint_fade(wp, 0.32, 0.35, 1.2);
		float plume = env_dam_plume(tri_plane, 0.18, 0.045) * upright;
		finish = mix(base_color.rgb, secondary_color.rgb, mineral * 0.28) * (0.92 + micro * 0.07);
		finish = env_concrete_patina(finish, plume * 0.38, (1.0 - plume) * 0.18 * wn.y);
		finish = env_top_dust(finish, wn.y, 0.34);
		finish = env_apply_ink_seam(finish, W1_INK, course_seam * 0.82);
		finish = env_cool_shadow_tint(finish, wn, W1_KEY_DIR, W1_COOL_SHADOW, 0.42);
		ao_val = clamp(1.0 - course_seam * 0.28 - plume * 0.16, 0.54, 1.0);
		ROUGHNESS = clamp(0.94 - plume * 0.12 + micro * 0.04, 0.74, 0.98);
		METALLIC = 0.0;
	}
	ALBEDO = finish;
	AO = ao_val;
	AO_LIGHT_AFFECT = 0.32;
	EMISSION = base_color.rgb * emission_energy * glow;
}
