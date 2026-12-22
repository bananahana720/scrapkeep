shader_type spatial;
render_mode diffuse_burley;
#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform vec4 base_color : source_color;
uniform vec4 secondary_color : source_color;
uniform vec3 half_extents;
// 0 recessed lens, 1 directional safety paint, 2 copper/charcoal grate, 3 cracked castwork.
uniform int finish_kind = 0;
uniform float emission_energy = 0.0;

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
		vec3 bezel = secondary_color.rgb * (0.94 + micro * 0.06);
		finish = mix(bezel, base_color.rgb * (0.95 - chevron * 0.4), lens);
		glow = lens * (1.0 - chevron * 0.55);
		ao_val = mix(0.84, 1.0, lens);
		ROUGHNESS = mix(0.68, 0.32, lens);
		METALLIC = mix(0.24, 0.08, lens);
	} else if (finish_kind == 1) {
		// Broad diagonal amber/charcoal bands read as an industrial landing, never a checker,
		// with pixel-footprint fade so distant markings stay shimmer-free at 35+ m/s.
		float band_fade = env_footprint_fade(wp, 0.5, 0.35, 1.15);
		float line = p.x + p.z + p.y;
		float bands = mix(0.48, groove(line, 2.0, 0.48), band_fade);
		float wear = 0.92 + micro * 0.07;
		finish = mix(base_color.rgb, secondary_color.rgb, bands) * wear;
		ROUGHNESS = clamp(0.84 - micro * 0.06, 0.68, 0.96);
		METALLIC = 0.16;
	} else if (finish_kind == 2) {
		// Bolted sluice floodgate iron grate: dissolves cleanly into mid-tone gunmetal before Nyquist aliasing.
		float grate_fade = env_footprint_fade(wp, 1.54, 0.32, 1.05);
		float raw_bars = max(groove(p.x, 0.65, 0.09), groove(p.z, 1.3, 0.09));
		float bars = mix(0.36, raw_bars, grate_fade);
		finish = mix(secondary_color.rgb * 0.42, base_color.rgb * (0.94 + micro * 0.08), bars);
		ao_val = mix(0.68, 1.0, bars);
		ROUGHNESS = clamp(mix(0.94, 0.46, bars) + micro * 0.05, 0.38, 0.96);
		METALLIC = bars * 0.55;
	} else {
		// Plain cast concrete and masonry.
		finish = base_color.rgb * (0.92 + micro * 0.07);
		ROUGHNESS = clamp(0.94 + micro * 0.04, 0.74, 0.98);
		METALLIC = 0.0;
	}
	ALBEDO = finish;
	AO = ao_val;
	AO_LIGHT_AFFECT = 0.32;
	EMISSION = base_color.rgb * emission_energy * glow;
}
