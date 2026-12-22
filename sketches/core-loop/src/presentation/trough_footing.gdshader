shader_type spatial;

// The poured blocks under the trough's legs: World 1's concrete, damp and earth-stained where it meets the ground.
#include "res://assets/shaders/world_concrete.gdshaderinc"

varying vec3 world;
varying vec3 world_n;
varying float over_m;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	over_m = UV.x;
}

void fragment() {
	Pour s = world_concrete(world, normalize(world_n));
	// UV.x is metres up from the block's foot, 1.7 m of which is in the ground.
	float splashed = 1.0 - smoothstep(1.7, 2.1, over_m + 0.25 * (world_patch(world.xz * 3.0) - 0.5));
	ALBEDO = mix(s.albedo * 0.82, vec3(0.30, 0.135, 0.06), splashed * 0.65);
	NORMAL = normalize((VIEW_MATRIX * vec4(s.normal, 0.0)).xyz);
	ROUGHNESS = s.roughness;
	AO = s.occlusion;
}
