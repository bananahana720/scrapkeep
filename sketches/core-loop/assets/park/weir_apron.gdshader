shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The slab the run starts on: World 1's poured concrete, with the canyon's own sand blown over its edges and into its
// low corners, so that no straight line shows where it ends.

#include "res://assets/shaders/world_concrete.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Half its width and half its length, in its own frame.
uniform vec2 half_m = vec2(15.0, 22.0);

const float BANK_M = 1.0;
const float DRIFT_M = 5.0;

varying vec3 world;
varying vec3 world_normal;
varying vec2 on_slab;

void vertex() {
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
	vec2 inside = half_m - abs(on_slab);
	float edge = min(inside.x, inside.y) - 0.35 * min(max(BANK_M * 3.0 - max(inside.x, inside.y), 0.0), 3.0);
	float reach = BANK_M + DRIFT_M * pow(world_patch(world.xz / 6.5), 2.0) + 1.1 * (world_patch(world.xz / 1.3) - 0.5);
	float fine = world_patch(world.xz * 6.0) * 0.6 + world_patch(world.xz * 17.0) * 0.4;
	float sand = 1.0 - smoothstep(-0.45, 0.55, edge - reach + (fine - 0.5) * 1.1);
	// A thin dusting lies ahead of the drift, and in the hollows of the pour.
	float dust = (1.0 - smoothstep(0.0, 6.0, edge - reach)) * 0.45 * smoothstep(0.25, 0.75, world_patch(world.xz / 2.2) * 0.6 + fine * 0.4);
	Surface soil = world_ground(world, vec3(0.0, 1.0, 0.0), vec4(0.0), 0.0);
	// The soil has its track already; bare concrete takes only a wet ball's stripe.
	vec3 bare = s.albedo;
	float sheen = s.roughness;
	vec3 unused = vec3(0.0);
	trail_mark(bare, unused, sheen, world.xz, n.y, s.pixel);
	ALBEDO = mix(bare, soil.albedo, max(sand, dust));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(s.normal, soil.normal, sand)), 0.0)).xyz);
	ROUGHNESS = mix(sheen, soil.roughness, max(sand, dust));
	AO = mix(s.occlusion, soil.occlusion, sand);
	SPECULAR = 0.3;
}
