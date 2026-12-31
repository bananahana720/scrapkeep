shader_type spatial;
// The bed the great ball rolls in: pale slabs, worn to a shine where it treads, a strip of bronze on each side to hold them
// and a narrow channel down the middle. UV is in metres: x across from the middle, y along. Dust lies over its edges.

const float HALF_M = 11.0;
const float SLAB_M = 3.0;
const float STRIP_AT = 5.4;
const float STRIP_HALF = 0.30;
const float CHANNEL_HALF = 0.42;
const float TREAD_M = 4.6;

const vec3 SLAB = vec3(0.400, 0.335, 0.250);
const vec3 SLAB_OLD = vec3(0.255, 0.208, 0.155);
const vec3 SHINE = vec3(0.620, 0.545, 0.420);
const vec3 JOINT = vec3(0.060, 0.050, 0.042);
const vec3 BRONZE = vec3(0.460, 0.235, 0.070);
const vec3 GREEN = vec3(0.045, 0.105, 0.072);
const vec3 DUST = vec3(0.150, 0.135, 0.120);

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float grain(vec2 p) {
	vec2 c = floor(p);
	vec2 n = floor(p + 1.0);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(dice(c), dice(vec2(n.x, c.y)), f.x), mix(dice(vec2(c.x, n.y)), dice(n), f.x), f.y);
}

// 1 on a line at `off` 0, no wider on the screen than it can be drawn without flicker.
float line(float off, float half_m, float pixel) {
	return (1.0 - smoothstep(half_m, half_m + pixel, off)) * clamp(half_m * 2.0 / pixel, 0.0, 1.0);
}

void fragment() {
	float x = UV.x;
	float off = abs(x);
	float pixel = max(length(dFdx(at)), length(dFdy(at))) + 0.004;
	float near = 1.0 - smoothstep(0.10, 0.45, pixel);
	float broad = grain(at.xz * 0.16) * 0.6 + grain(at.xz * 0.47 + 9.0) * 0.4;
	float small = mix(0.5, grain(at.xz * 5.3), near);
	float edge = off + 2.6 * (broad - 0.5) + 0.7 * (small - 0.5);
	if (edge > HALF_M - 0.6) {
		discard;
	}
	// Each course of slabs is laid half a slab on from the next.
	float course = floor((off - CHANNEL_HALF) / 2.45);
	float along = UV.y / SLAB_M + 0.5 * mod(course, 2.0);
	float own = dice(vec2(floor(along), course * sign(x) + 40.0));
	vec3 look = mix(SLAB_OLD, SLAB, clamp(0.25 + 0.5 * broad + 0.5 * (own - 0.5) + 0.3 * (small - 0.5), 0.0, 1.0));
	float tread = 1.0 - smoothstep(TREAD_M - 2.4, TREAD_M + 0.8, off + 0.8 * (broad - 0.5));
	look = mix(look, SHINE, tread * (0.45 + 0.35 * broad));
	float gap = min(fract(along), 1.0 - fract(along)) * SLAB_M;
	float across = abs(fract((off - CHANNEL_HALF) / 2.45 + 0.5) - 0.5) * 2.45;
	float joint = max(line(gap, 0.035, pixel), line(across, 0.03, pixel)) * near;
	look = mix(look, JOINT, joint * 0.85);
	float strip = line(abs(off - STRIP_AT), STRIP_HALF, pixel);
	float bolt = line(length(vec2(off - STRIP_AT, (fract(UV.y / 1.5) - 0.5) * 1.5)), 0.075, pixel) * near;
	float lining = line(abs(off - CHANNEL_HALF), 0.10, pixel);
	float bronze = max(strip, lining);
	vec3 metal = mix(BRONZE, GREEN, smoothstep(0.50, 0.75, broad + 0.35 * (small - 0.5)) * 0.8);
	look = mix(look, metal * (1.0 + 1.1 * bolt), bronze);
	look = mix(look, JOINT, line(off, CHANNEL_HALF - 0.12, pixel) * 0.88);
	float dust = smoothstep(6.2, 10.4, edge);
	look = mix(look, DUST * (0.75 + 0.5 * small), dust * 0.85);
	ALBEDO = look;
	METALLIC = bronze * 0.4 * (1.0 - dust);
	ROUGHNESS = mix(mix(0.88, 0.40, tread), 0.42, bronze) + 0.12 * (small - 0.5) + 0.4 * dust * (1.0 - tread);
	SPECULAR = 0.4;
}
