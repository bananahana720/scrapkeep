// The air between the lens and far land, and the scanned sky behind it. Red light
// carries farthest and blue is scattered first, so shade turns blue while sunlit rock
// still shows its colour. Haze takes the colour the sky has just over the horizon in
// that direction, so the last ridge melts into it. Dust lies in the lowest band.
uniform sampler2D sky_light : filter_linear, repeat_enable;
uniform float sky_turn = 0.0;
uniform float sky_level = 1.0;
uniform vec3 air_tint : source_color = vec3(1.0);
uniform float air_density = 0.000055;
uniform float air_dust = 0.00005;
uniform float air_dust_top = 170.0;
uniform float air_floor = 0.0;

const float SKY_TOP = 64.0;
const float SKY_LOW = -2.0;

vec2 sky_uv(vec3 toward) {
	float up = degrees(asin(clamp(toward.y, -1.0, 1.0)));
	return vec2(sky_turn - atan(toward.x, toward.z) / TAU, clamp((SKY_TOP - up) / (SKY_TOP - SKY_LOW), 0.004, 0.996));
}

// How much of the red, green and blue light gets through.
vec3 air_through(vec3 eye, vec3 place) {
	float far_m = distance(eye, place);
	float a = max(eye.y - air_floor, 0.0) / air_dust_top;
	float b = max(place.y - air_floor, 0.0) / air_dust_top;
	float slope = b - a;
	float dust = abs(slope) < 0.001 ? exp(-a) : (exp(-a) - exp(-b)) / slope;
	return exp(-far_m * (air_density * vec3(0.62, 1.0, 1.85) + air_dust * dust));
}

vec3 air_light(vec3 toward) {
	vec2 at = sky_uv(toward);
	at.y = 0.93;
	vec3 c = vec3(0.0);
	for (int i = -2; i <= 2; i++) {
		c += textureLod(sky_light, at + vec2(float(i) * 0.012, 0.0), 0.0).rgb;
	}
	return c * 0.2 * sky_level * air_tint;
}
