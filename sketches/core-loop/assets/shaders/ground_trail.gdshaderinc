// What the ball left behind: a pressed groove on soft ground, a faint scuff on rock and a wet
// stripe out of water. It stays darker than any danger mark and never glows. src/presentation/ground_trail.gd writes the texels and holds the same numbers.
#ifndef SCRAPKEEP_GROUND_TRAIL
#define SCRAPKEEP_GROUND_TRAIL

global uniform sampler2DArray ground_trail : filter_linear, repeat_disable;
global uniform float ground_trail_now;

// x: how hard it is pressed. y: how wet. Both faded by age. z: 1 on rock. w: 1 where a
// track passed within a metre lately.
vec4 trail_at(vec2 p) {
	vec2 tile = floor(p / 16.0);
	vec2 inside = (p / 16.0 - tile) * 64.0;
	vec2 slot = mod(tile, 8.0);
	int layer = int(slot.x + 8.0 * slot.y);
	vec4 meta = texelFetch(ground_trail, ivec3(ivec2(clamp(inside, vec2(0.0), vec2(63.0))), layer), 0);
	vec2 square = mod(floor(p / 128.0), 8.0);
	float code = floor(meta.b * 255.0 + 0.5);
	// Squares count from 1, so that a blank texel belongs to none of them.
	if (abs(mod(code, 128.0) - (square.x * 8.0 + square.y + 1.0)) > 0.5) {
		return vec4(0.0);
	}
	float age = mod(ground_trail_now - meta.g * 255.0, 256.0) / 4.0;
	if (age > 20.0) {
		return vec4(0.0);
	}
	vec4 soft = textureLod(ground_trail, vec3(inside / 64.0, float(layer)), 0.0);
	float left = 1.0 - smoothstep(10.0, 20.0, age);
	return vec4(soft.r * left, soft.a * left, step(127.5, code), 1.0);
}

// `level` is the up part of the face's normal, `pixel` the size of a pixel on the ground.
void trail_mark(inout vec3 albedo, inout vec3 slope, inout float roughness, vec2 p, float level, float pixel) {
	float seen = smoothstep(0.6, 0.75, level) * (1.0 - smoothstep(0.25, 0.9, pixel));
	if (ground_trail_now < 0.0 || seen <= 0.0) {
		return;
	}
	const float STEP = 0.2;
	vec4 mark = trail_at(p);
	// The stamp reaches further than the groove, so clean ground costs one look.
	if (mark.w == 0.0) {
		return;
	}
	vec4 east = trail_at(p + vec2(STEP, 0.0));
	vec4 west = trail_at(p - vec2(STEP, 0.0));
	vec4 south = trail_at(p + vec2(0.0, STEP));
	vec4 north = trail_at(p - vec2(0.0, STEP));
	if (max(mark.x, max(max(east.x, west.x), max(south.x, north.x))) <= 0.0) {
		return;
	}
	float press = mark.x * seen;
	// The first world's gameplay ground is all one sandstone, so its rock plates are read
	// from the same map that paints them.
	if (world_beds.x != 0.0 && world_column_m == 0.0 && world_excavation.z == 0.0) {
		float slab = world_deposit_masks(vec3(p.x, 0.0, p.y), world_deposit_at(vec3(p.x, 0.0, p.y)), 0.0).b;
		mark.z = max(mark.z, smoothstep(0.15, 0.55, slab));
	}
	// Soft ground: a darker groove the light falls down into. Nothing here is painted paler:
	// the lit side of the lip is only the sun on its shape, and goes out in the shade.
	float soft = 1.0 - mark.z;
	albedo *= 1.0 - 0.24 * soft * press;
	slope += vec3(east.x - west.x, 0.0, south.x - north.x) * (0.55 * soft * seen);
	// Rock takes no groove: a broken pale scuff of ground-off stone.
	float grain = world_patch(p * 7.0) * world_patch(p * 2.3 + 5.1);
	albedo *= 1.0 + 0.3 * mark.z * press * (1.0 - mark.y) * smoothstep(0.08, 0.34, grain);
	float wet = mark.y * press;
	albedo *= 1.0 - 0.45 * wet;
	roughness = mix(roughness, 0.22, wet);
}

#endif
