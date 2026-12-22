// The sea of cloud under the high parks. The sheet draws its top, and far land fades
// into the same top, so no edge shows where a table stands in it.
uniform float sea_level = -10000.0;
uniform vec2 sea_wind = vec2(5.0, 2.2);

float sea_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)),
			dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(i + vec2(1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// Height of the top above the sea's level. Rolls the size of hills, billows on them.
float sea_top(vec2 at, float t, float pixel) {
	vec2 p = at - sea_wind * t;
	vec2 bend = 210.0 * vec2(sea_noise(p / 760.0 + 3.0), sea_noise(p / 760.0 + 71.0));
	float roll = sea_noise((p + bend) / 1450.0);
	float hill = 1.0 - abs(2.0 * sea_noise((p + bend) / 470.0 + 11.0) - 1.0);
	float puff = 1.0 - abs(2.0 * sea_noise((p + 0.5 * bend) / 150.0 - 0.02 * t) - 1.0);
	float curl = 1.0 - abs(2.0 * sea_noise(p / 52.0 + 0.03 * t + 5.0) - 1.0);
	return 120.0 * roll + 58.0 * hill * hill + 20.0 * puff * (1.0 - smoothstep(40.0, 120.0, pixel))
			+ 7.0 * curl * (1.0 - smoothstep(12.0, 40.0, pixel)) - 90.0;
}
