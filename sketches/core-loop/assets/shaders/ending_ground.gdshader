shader_type spatial;

// The ground of the places the ending's pictures stand in: the world's open soil laid as turned
// patches so its repeat does not show, gravel and slab in ragged spreads, and the bare beds where
// the ground stands up. A poured apron, where a place has one, is slabs with joints between them.

#include "res://assets/shaders/world_surface.gdshaderinc"

// Corners of the apron: least x and z, then most. Nothing is poured where they are equal.
uniform vec4 paved = vec4(0.0);
uniform float joint_m = 6.0;

varying vec3 at;
varying vec3 face;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 n = normalize(face);
	float big = world_patch(at.xz / 23.0);
	float mid = world_patch(at.xz / 7.3 + 11.0);
	float small = world_patch(at.xz / 2.1 + 4.0);
	float grit = world_patch(at.xz * 1.3);
	float gravel = smoothstep(0.45, 0.72, world_patch(at.xz / 5.2 + 23.0) + 0.35 * (small - 0.5));
	float slab = 0.7 * smoothstep(0.6, 0.82, big + 0.5 * (small - 0.5) + 0.3 * (grit - 0.5));
	vec2 inset = min(at.xz - paved.xy, paved.zw - at.xz);
	float poured = paved.z > paved.x ? smoothstep(-0.05, 0.05, min(inset.x, inset.y) + 0.5 * (small - 0.5)) : 0.0;
	gravel *= 1.0 - poured;
	slab = mix(slab, 1.0, poured);
	Surface ground = world_ground(at, n, vec4(0.0, gravel, slab, 0.0), 0.0);
	float loose = (1.0 - slab) * (1.0 - 0.6 * gravel);
	if (loose > 0.01) {
		WorldScan soil = world_scatter(world_floor_layers.x, at.xz, dFdx(at.xz), dFdy(at.xz), 2.3);
		ground.albedo = mix(ground.albedo, soil.ah.rgb * vec3(1.45, 1.58, 1.64), loose);
		vec3 tilt = soil.slope - n * dot(n, soil.slope);
		ground.normal = normalize(mix(ground.normal, normalize(n + tilt * 0.7), loose));
	}
	float bare = smoothstep(0.93, 0.78, n.y + 0.08 * (mid - 0.5));
	vec3 albedo = ground.albedo;
	vec3 normal = ground.normal;
	float roughness = ground.roughness;
	if (bare > 0.001) {
		Surface stone = world_rock(at, n, 0.3, 0.0);
		albedo = mix(albedo, stone.albedo, bare);
		normal = normalize(mix(normal, stone.normal, bare));
		roughness = mix(roughness, stone.roughness, bare);
	}
	// Far off, the small scans give way to their mean.
	float far = smoothstep(0.03, 0.14, max(length(dFdx(at.xz)), length(dFdy(at.xz)))) * (1.0 - bare);
	vec3 mean = textureLod(world_ah, vec3(0.5, 0.5, world_floor_layers.x), 12.0).rgb * vec3(1.45, 1.58, 1.64);
	albedo = mix(albedo, mean * (0.82 + 0.36 * mid), far);
	normal = normalize(mix(normal, n, far));
	albedo *= 0.74 + 0.5 * world_patch(at.xz / 61.0 + 3.0);

	if (poured > 0.0) {
		// Each pour took its own shade, the joints are sunk and hold dirt, and water has stood on it.
		vec2 cell = floor(at.xz / joint_m);
		vec2 off = (at.xz / joint_m - cell - 0.5) * joint_m;
		vec2 edge = 0.5 * joint_m - abs(off);
		float pixel = max(length(dFdx(at.xz)), length(dFdy(at.xz)));
		float joint = (1.0 - smoothstep(0.02, 0.05 + pixel, min(edge.x, edge.y))) * poured;
		float pour = 0.86 + 0.28 * world_patch(cell * 0.73 + 5.0);
		float stain = smoothstep(0.52, 0.74, world_patch(at.xz / 4.1 + 40.0) + 0.3 * (grit - 0.5));
		// Warm cream-grey, the colour of the dam it was poured with.
		vec3 cement = vec3(1.16, 1.1, 0.98) * (0.55 * dot(albedo, vec3(0.3, 0.6, 0.1)) + 0.1);
		albedo = mix(albedo, cement * pour * (1.0 - 0.28 * stain), poured);
		albedo = mix(albedo, albedo * 0.4, joint);
		roughness = mix(roughness, 0.55, stain * poured);
		vec2 lip = sign(off) * (1.0 - smoothstep(0.05, 0.16, edge)) * poured;
		normal = normalize(normal + vec3(lip.x, 0.0, lip.y) * 0.5);
	}

	ALBEDO = albedo;
	NORMAL = normalize(mat3(VIEW_MATRIX) * normal);
	ROUGHNESS = roughness;
	SPECULAR = 0.25;
	AO = ground.occlusion;
	AO_LIGHT_AFFECT = 0.38;
}
