shader_type spatial;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Shared surface for loose rock (blocks, stones, scree, fallen basalt drums, slabs, caps).
// Reads COLOR_0 mask from the rubble GLBs: R = dust on upward faces, G = wet foot, B = old varnish (0 on fresh breaks).
varying vec3 world_point;
varying vec3 world_face;
varying vec3 mask_rgb;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_face = MODEL_NORMAL_MATRIX * NORMAL;
	mask_rgb = COLOR.rgb;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 p = world_point;
	vec3 n = normalize(world_face);
	float dust = clamp(mask_rgb.r, 0.0, 1.0);
	float wet = clamp(mask_rgb.g, 0.0, 1.0);
	float old_varnish = clamp(mask_rgb.b, 0.0, 1.0);
	Surface stone = world_rock(p, n, dust * 0.85, wet * 0.65);
	// Fresh breaks (B = 0) lift slightly brighter and cooler; weathered faces (B -> 1) darken with desert varnish.
	vec3 fresh_lift = mix(vec3(1.16, 1.12, 1.08), vec3(0.76, 0.72, 0.70), old_varnish);
	ALBEDO = stone.albedo * fresh_lift;
	NORMAL = normalize(mat3(VIEW_MATRIX) * stone.normal);
	SPECULAR = 0.28;
	ROUGHNESS = clamp(stone.roughness + (1.0 - old_varnish) * 0.06, 0.24, 0.98);
	AO = stone.occlusion;
	AO_LIGHT_AFFECT = 0.38;
}
