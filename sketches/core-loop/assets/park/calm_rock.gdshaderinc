// A wall seen from afar. The scans of the near rock are bedded a hand thick, which breaks into flecks where a bed is finer than
// the picture. So with the distance they give way to the few broad flows the wall is built of, one dark seam under each.

// From this far on, and wholly from there. 0 where a park keeps its scans all the way.
uniform vec2 calm_from_m = vec2(0.0);
const float CALM_FLOW_M = 19.0;

float calm_share(float far_m) {
	return calm_from_m.y > 0.0 ? smoothstep(calm_from_m.x, calm_from_m.y, far_m) : 0.0;
}

// `pixel` is how many metres of the wall one of the picture is.
vec3 calm_layers(vec3 p, float pixel, vec3 light_stone, vec3 dark_stone) {
	float bend = 13.0 * (world_patch(p.xz / 170.0) - 0.5) + 3.0 * (world_patch(p.xz / 41.0) - 0.5);
	float bed = (p.y + bend) / CALM_FLOW_M;
	float flow = floor(bed);
	float up = fract(bed);
	float soft = clamp(pixel / CALM_FLOW_M, 0.02, 0.4);
	float tone = mix(world_grain(vec2(flow, 3.7)), world_grain(vec2(floor(flow + 1.5), 3.7)), smoothstep(1.0 - soft, 1.0, up));
	// Broad faces, weathered in columns taller than they are wide.
	float face = world_patch(vec2((p.x + p.z) / 34.0, p.y / 70.0)) * 0.6 + world_patch(vec2((p.x - p.z) / 13.0, p.y / 37.0)) * 0.4;
	float seam = 1.0 - smoothstep(0.0, 0.10 + soft, up);
	vec3 stone = mix(dark_stone, light_stone, clamp(0.25 + 0.55 * tone + 0.9 * (face - 0.5), 0.0, 1.0));
	return stone * (1.0 - 0.42 * seam);
}
