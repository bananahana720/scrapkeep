// The air between the lens and far land. Red light carries farthest and blue is
// scattered first, so shade turns blue while sunlit rock still shows its colour.
// Near the lens it equals the park's own fog. Dust lies in the lowest band.
uniform vec3 air_colour : source_color = vec3(0.58, 0.68, 0.80);
uniform vec3 air_glow : source_color = vec3(0.90, 0.70, 0.48);
uniform vec3 air_sun = vec3(0.0, 1.0, 0.0);
uniform float air_density = 0.00012;
uniform float air_dust = 0.00007;
uniform float air_dust_top = 160.0;
uniform float air_floor = 0.0;

// How much of the red, green and blue light gets through.
vec3 air_through(vec3 eye, vec3 place) {
	float far_m = distance(eye, place);
	// Mean density of a layer that thins with height, along a slanted sight line.
	float a = max(eye.y - air_floor, 0.0) / air_dust_top;
	float b = max(place.y - air_floor, 0.0) / air_dust_top;
	float slope = b - a;
	float dust = abs(slope) < 0.001 ? exp(-a) : (exp(-a) - exp(-b)) / slope;
	return exp(-far_m * (air_density * vec3(0.62, 1.0, 1.75) + air_dust * dust));
}

vec3 air_light(vec3 toward) {
	float glow = max(dot(toward, air_sun), 0.0);
	float low = 1.0 - smoothstep(0.0, 0.35, abs(toward.y));
	return air_colour + air_glow * (0.16 * pow(glow, 3.0) + 0.45 * pow(glow, 24.0)) * (0.4 + 0.6 * low);
}
