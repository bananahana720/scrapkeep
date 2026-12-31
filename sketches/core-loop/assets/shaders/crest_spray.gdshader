shader_type canvas_item;
render_mode unshaded;
const float SURGE_S = 2.6;
uniform float wash = 0.0;
// Seconds since the spray came up. It stands still where the player wants little motion.
uniform float clock = 0.0;
float spray_noise(vec2 p) {
	vec2 a = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 n = dot(a, vec2(23.0, 57.0)) + vec4(0.0, 23.0, 57.0, 80.0);
	vec4 r = fract(sin(n) * 1437.2);
	return mix(mix(r.x, r.y, f.x), mix(r.z, r.w, f.x), f.y);
}
// Clouds: every layer is finer, stands at another angle and rises at its own pace, so no grid shows through.
float spray_clouds(vec2 p, float rise) {
	mat2 turn = mat2(vec2(0.84, 0.54), vec2(-0.54, 0.84));
	mat2 grid = turn;
	float sum = 0.0;
	float share = 0.4;
	for (int i = 0; i < 4; i++) {
		sum += share * spray_noise(grid * (p + vec2(0.0, rise)) + 17.3 * float(i));
		grid = 1.9 * turn * grid;
		rise *= 1.15;
		share *= 0.62;
	}
	return sum / 0.897;
}
void fragment() {
	vec2 uv = UV - 0.5;
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float t = clock;
	vec2 p = uv * vec2(6.5, 5.0) + vec2(0.0, t * 2.6);
	vec2 q = uv * vec2(11.0, 7.0);
	float mist = spray_clouds(q + 0.5 * spray_noise(q * 0.8 + vec2(3.1, t * 2.0)), t * 2.8);
	float beads = smoothstep(0.76, 0.9, spray_noise(p * vec2(10.0, 3.0) + t * 4.0));
	float weight = mist * 0.36 + length(uv) * 0.24 + UV.y * 0.21;
	vec3 colour = mix(vec3(0.30, 0.57, 0.59), vec3(0.91, 0.95, 0.89), mist + beads * 0.16);
	// A heavier wave climbs through, dark in front and white behind its edge. Each leans another way.
	float lean = uv.x * (fract(floor(t / SURGE_S) * 0.618) - 0.4) * 0.5;
	float climb = 1.0 - UV.y - uv.x * uv.x * 0.22 + lean + (mist - 0.5) * 0.45;
	float past = fract(t / SURGE_S) * 2.3 - 0.45 - climb;
	float edge = smoothstep(-0.03, 0.05, past);
	colour = mix(colour, vec3(0.16, 0.38, 0.42), 0.62 * smoothstep(-0.42, -0.04, past) * (1.0 - edge));
	colour = mix(colour, vec3(0.94, 0.97, 0.92), 0.75 * edge * (1.0 - smoothstep(0.03, 0.5, past)));
	COLOR = vec4(colour, smoothstep(0.76, 1.16, weight + wash * 1.2));
}
