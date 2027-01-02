// The bed the great ball rolls in: pale slabs, worn to a shine where it treads, a strip of bronze on each side to hold them
// and a narrow channel down the middle. For its own skin (groove.gdshader) and for ground that has it in itself (great_bowl.gdshader).
#ifndef SCRAPKEEP_GROOVE
#define SCRAPKEEP_GROOVE

const float GROOVE_HALF_M = 11.0;
const float GROOVE_SLAB_M = 3.0;
const float GROOVE_STRIP_AT = 5.4;
const float GROOVE_STRIP_HALF = 0.30;
const float GROOVE_CHANNEL_HALF = 0.42;
const float GROOVE_TREAD_M = 4.6;

const vec3 GROOVE_SLAB = vec3(0.400, 0.335, 0.250);
const vec3 GROOVE_SLAB_OLD = vec3(0.255, 0.208, 0.155);
const vec3 GROOVE_SHINE = vec3(0.620, 0.545, 0.420);
const vec3 GROOVE_JOINT = vec3(0.060, 0.050, 0.042);
const vec3 GROOVE_BRONZE = vec3(0.460, 0.235, 0.070);
const vec3 GROOVE_GREEN = vec3(0.045, 0.105, 0.072);
const vec3 GROOVE_DUST = vec3(0.150, 0.135, 0.120);

struct Groove {
	vec3 albedo;
	float metal;
	float rough;
	// 0 where it has ended in the dust.
	float there;
	float strip;
};

float groove_dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float groove_grain(vec2 p) {
	vec2 c = floor(p);
	vec2 n = floor(p + 1.0);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(groove_dice(c), groove_dice(vec2(n.x, c.y)), f.x), mix(groove_dice(vec2(c.x, n.y)), groove_dice(n), f.x), f.y);
}

// 1 on a line at `off` 0, no wider on the screen than it can be drawn without flicker.
float groove_line(float off, float half_m, float pixel) {
	return (1.0 - smoothstep(half_m, half_m + pixel, off)) * clamp(half_m * 2.0 / pixel, 0.0, 1.0);
}

// `uv` is in metres, x across from the middle and y along. `at` is where that is, and `pixel` how many metres one pixel covers there.
Groove groove(vec2 uv, vec3 at, float pixel) {
	float x = uv.x;
	float off = abs(x);
	float near = 1.0 - smoothstep(0.10, 0.45, pixel);
	float broad = groove_grain(at.xz * 0.16) * 0.6 + groove_grain(at.xz * 0.47 + 9.0) * 0.4;
	float small = mix(0.5, groove_grain(at.xz * 5.3), near);
	float edge = off + 2.6 * (broad - 0.5) + 0.7 * (small - 0.5);
	// Each course of slabs is laid half a slab on from the next.
	float course = floor((off - GROOVE_CHANNEL_HALF) / 2.45);
	float along = uv.y / GROOVE_SLAB_M + 0.5 * mod(course, 2.0);
	float own = groove_dice(vec2(floor(along), course * sign(x) + 40.0));
	vec3 look = mix(GROOVE_SLAB_OLD, GROOVE_SLAB, clamp(0.25 + 0.5 * broad + 0.5 * (own - 0.5) + 0.3 * (small - 0.5), 0.0, 1.0));
	float tread = 1.0 - smoothstep(GROOVE_TREAD_M - 2.4, GROOVE_TREAD_M + 0.8, off + 0.8 * (broad - 0.5));
	look = mix(look, GROOVE_SHINE, tread * (0.45 + 0.35 * broad));
	float gap = min(fract(along), 1.0 - fract(along)) * GROOVE_SLAB_M;
	float across = abs(fract((off - GROOVE_CHANNEL_HALF) / 2.45 + 0.5) - 0.5) * 2.45;
	float joint = max(groove_line(gap, 0.035, pixel), groove_line(across, 0.03, pixel)) * near;
	look = mix(look, GROOVE_JOINT, joint * 0.85);
	float strip = groove_line(abs(off - GROOVE_STRIP_AT), GROOVE_STRIP_HALF, pixel);
	float bolt = groove_line(length(vec2(off - GROOVE_STRIP_AT, (fract(uv.y / 1.5) - 0.5) * 1.5)), 0.075, pixel) * near;
	float lining = groove_line(abs(off - GROOVE_CHANNEL_HALF), 0.10, pixel);
	float bronze = max(strip, lining);
	vec3 metal = mix(GROOVE_BRONZE, GROOVE_GREEN, smoothstep(0.50, 0.75, broad + 0.35 * (small - 0.5)) * 0.8);
	look = mix(look, metal * (1.0 + 1.1 * bolt), bronze);
	look = mix(look, GROOVE_JOINT, groove_line(off, GROOVE_CHANNEL_HALF - 0.12, pixel) * 0.88);
	float dust = smoothstep(6.2, 10.4, edge);
	look = mix(look, GROOVE_DUST * (0.75 + 0.5 * small), dust * 0.85);
	return Groove(look, bronze * 0.4 * (1.0 - dust), mix(mix(0.88, 0.40, tread), 0.42, bronze) + 0.12 * (small - 0.5) + 0.4 * dust * (1.0 - tread),
		1.0 - step(GROOVE_HALF_M - 0.6, edge), strip * (1.0 - dust));
}

#endif
