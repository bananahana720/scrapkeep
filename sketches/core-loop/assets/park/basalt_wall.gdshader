shader_type spatial;
render_mode cull_disabled;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

varying vec3 position;
varying vec3 face;

void vertex() {
	position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(face) * (FRONT_FACING ? 1.0 : -1.0);
	Surface basalt = world_rock(position, n, 0.73, 0.0);
	ALBEDO = basalt.albedo;
	NORMAL = normalize(mat3(VIEW_MATRIX) * basalt.normal);
	AO = basalt.occlusion;
	AO_LIGHT_AFFECT = 0.43;
	ROUGHNESS = basalt.roughness;
	SPECULAR = 0.32;
}
