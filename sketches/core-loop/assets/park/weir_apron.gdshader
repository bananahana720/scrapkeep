shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The slab the run starts on: World 1's poured concrete, with the canyon's own sand blown over its edges and into its
// low corners, so that no straight line shows where it ends.

#include "res://assets/shaders/world_concrete.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Half its width and half its length, in its own frame.
uniform vec2 half_m = vec2(15.0, 22.0);
// Per-instance overrides so draped slabs reuse this material with zero new .tres and clear Terrain3D's grid.
instance uniform vec2 slab_half_m = vec2(0.0);
instance uniform float skin_lift = 0.0;
instance uniform float slope_drift = 0.0;

const float BANK_M = 1.0;
const float DRIFT_M = 5.0;

varying vec3 world;
varying vec3 world_normal;
varying vec2 on_slab;

void vertex() {
	VERTEX.y += skin_lift;
	on_slab = VERTEX.xz;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = normalize(world_normal);
	Pour s = world_concrete(world, n);
	float chroma = max(COLOR.r, max(COLOR.g, COLOR.b)) - min(COLOR.r, min(COLOR.g, COLOR.b));
	if (chroma > 0.05 * max(COLOR.r, max(COLOR.g, COLOR.b)) && COLOR.g > COLOR.r) {
		// The painted lane has worn off where the balls roll.
		float flake = smoothstep(0.42, 0.62, world_patch(world.xz * 1.7) * 0.6 + world_patch(world.xz * 0.31) * 0.5);
		s.albedo = mix(COLOR.rgb * 0.8, s.albedo, flake * 0.85);
	}
	vec2 h_m = slab_half_m.x > 0.0 ? slab_half_m : half_m;
	vec2 inside = h_m - abs(on_slab);
	float edge = min(inside.x, inside.y) - 0.35 * min(max(BANK_M * 3.0 - max(inside.x, inside.y), 0.0), 3.0);
	float reach = BANK_M + DRIFT_M * pow(world_patch(world.xz / 6.5), 2.0) + 1.1 * (world_patch(world.xz / 1.3) - 0.5);
	float fine = world_patch(world.xz * 6.0) * 0.6 + world_patch(world.xz * 17.0) * 0.4;
	float sand = 1.0 - smoothstep(-0.45, 0.55, edge - reach + (fine - 0.5) * 1.1);
	// On draped decks where a ridge meets the concrete, drift canyon sand raggedly over the cross-sloped seam.
	if (slope_drift > 0.0 && n.y > 0.45) {
		float cross_w = abs(n.x) + (world_patch(world.xz / 3.2) - 0.5) * 0.22 + (fine - 0.5) * 0.14;
		float seam = smoothstep(0.18, 0.44, cross_w) * slope_drift;
		sand = max(sand, seam);
	}
	// A thin dusting lies ahead of the drift, and in the hollows of the pour.
	float dust = (1.0 - smoothstep(0.0, 6.0, edge - reach)) * 0.45 * smoothstep(0.25, 0.75, world_patch(world.xz / 2.2) * 0.6 + fine * 0.4);
	Surface soil = world_ground(world, vec3(0.0, 1.0, 0.0), vec4(0.0), 0.0);
	ALBEDO = mix(s.albedo, soil.albedo, max(sand, dust));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(s.normal, soil.normal, sand)), 0.0)).xyz);
	ROUGHNESS = mix(s.roughness, soil.roughness, max(sand, dust));
	AO = mix(s.occlusion, soil.occlusion, sand);
	SPECULAR = 0.3;
}
