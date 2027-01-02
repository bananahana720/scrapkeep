shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
// The sky over the last bowl in the hour before morning. It stays night overhead. `day` lets the morning in low over the end of
// the climb, which lies along +z.

const vec3 NIGHT = vec3(0.026, 0.042, 0.100);
const vec3 LOW = vec3(0.090, 0.126, 0.220);
const vec3 PALE = vec3(0.400, 0.440, 0.480);
const vec3 STRAW = vec3(0.560, 0.450, 0.330);
const vec3 DAY = vec3(0.720, 0.800, 0.880);
const float STARS = 210.0;

uniform float day : hint_range(0.0, 1.0) = 0.1;

// 1 for what closes the hole in the vault: the day itself, the same all over.
uniform float lid = 0.0;

varying vec3 way;

void vertex() {
	way = VERTEX;
}

float dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec3 d = normalize(way);
	float up = max(d.y, 0.0);
	vec3 look = mix(LOW, NIGHT, smoothstep(0.0, 0.90, up));
	float toward = 0.5 + 0.5 * d.z / max(length(d.xz), 0.001);
	float reach = mix(0.10, 0.75, day);
	float glow = pow(toward, mix(5.0, 1.6, day)) * exp(-up / reach);
	look = mix(look, PALE, clamp(glow * day * 1.15, 0.0, 1.0));
	look = mix(look, STRAW, clamp(pow(toward, 7.0) * exp(-up / 0.10) * day, 0.0, 1.0) * 0.8);
	// A few stars. They go as it gets light.
	vec2 cell = vec2(atan(d.x, d.z) * STARS * 0.32, asin(d.y) * STARS * 0.32);
	vec2 own = floor(cell);
	float one = step(0.985, dice(own));
	float off = length(fract(cell) - 0.3 - 0.4 * vec2(dice(own + 7.0), dice(own + 13.0)));
	look += vec3(0.50, 0.55, 0.62) * one * (1.0 - smoothstep(0.05, 0.16, off)) * smoothstep(0.12, 0.35, up) * (1.0 - smoothstep(0.1, 0.6, day)) * dice(own + 3.0);
	ALBEDO = mix(look, mix(LOW, DAY, day), lid);
}
