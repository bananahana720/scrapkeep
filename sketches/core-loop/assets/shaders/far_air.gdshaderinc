// The air between the lens and far land, and the scanned sky behind it. Red light
// carries farthest and blue is scattered first, so shade turns blue while sunlit rock
// still shows its colour. Haze takes the colour the sky has just over the horizon in
// that direction, so the last ridge melts into it. Dust lies in the lowest band.
uniform sampler2D sky_light : filter_linear, repeat_enable;
uniform float sky_turn = 0.0;
uniform float sky_level = 1.0;
// A look with a sky of its own, as a night shift has, grades the scan the way time_sky.gdshader grades its picture.
uniform float own_sky = 0.0;
uniform vec3 own_top : source_color = vec3(1.0);
uniform vec3 own_horizon : source_color = vec3(1.0);
uniform float own_recolor = 0.0;
uniform float own_highlight = 65504.0;
uniform float own_energy = 1.0;
uniform vec3 air_tint : source_color = vec3(1.0);
uniform float air_density = 0.000040;
uniform vec3 air_colours = vec3(0.62, 1.0, 1.85);
uniform float air_dust = 0.00003;
uniform float air_dust_top = 170.0;
uniform float air_floor = 0.0;
// The brightest the haze gets, for a park whose low sun would otherwise wash the far rock before it out to white.
uniform float air_most = 65504.0;
// The park's own fog, as the engine lays it over near scenery. Weather thickens it.
uniform float park_fog = 0.0;
uniform vec3 park_fog_colour = vec3(0.0);
uniform vec3 park_fog_sun = vec3(0.0);
uniform vec3 park_sun_way = vec3(0.0, 1.0, 0.0);

const float SKY_TOP = 64.0;
const float SKY_LOW = -2.0;

vec2 sky_uv(vec3 toward) {
	float up = degrees(asin(clamp(toward.y, -1.0, 1.0)));
	return vec2(sky_turn - atan(toward.x, toward.z) / TAU, clamp((SKY_TOP - up) / (SKY_TOP - SKY_LOW), 0.004, 0.996));
}

vec3 own_look(vec3 c, float up) {
	if (own_sky <= 0.0) {
		return c;
	}
	vec3 capped = min(c, vec3(own_highlight));
	vec3 grey = vec3(dot(capped, vec3(0.2126, 0.7152, 0.0722)));
	vec3 tint = mix(own_horizon, own_top, smoothstep(-0.05, 0.6, up));
	return mix(c, mix(capped, grey, own_recolor) * tint * own_energy, own_sky);
}

// How much of the red, green and blue light gets through.
vec3 air_through(vec3 eye, vec3 place) {
	float far_m = distance(eye, place);
	float a = max(eye.y - air_floor, 0.0) / air_dust_top;
	float b = max(place.y - air_floor, 0.0) / air_dust_top;
	float slope = b - a;
	float dust = abs(slope) < 0.001 ? exp(-a) : (exp(-a) - exp(-b)) / slope;
	return exp(-far_m * (air_density * air_colours + air_dust * dust));
}

vec3 air_light(vec3 toward) {
	vec2 at = sky_uv(toward);
	at.y = 0.93;
	vec3 c = vec3(0.0);
	// A wide slice, or a low sun would stand in the haze as columns.
	float sum = 0.0;
	for (int i = -5; i <= 5; i++) {
		float w = exp(-0.09 * float(i * i));
		vec3 one = textureLod(sky_light, at + vec2(float(i) * 0.016, 0.0), 0.0).rgb;
		c += w * one / (1.0 + 0.35 * max(one.r, max(one.g, one.b)));
		sum += w;
	}
	c /= sum;
	c = own_look(c / max(1.0 - 0.35 * max(c.r, max(c.g, c.b)), 0.2), 0.0) * sky_level * air_tint;
	// It nears that ceiling slowly and keeps its colour.
	float peak = max(c.r, max(c.g, c.b));
	float knee = 0.6 * air_most;
	float more = max(peak - knee, 0.0);
	float held = min(peak, knee) + more * (air_most - knee) / (more + air_most - knee);
	return c * (held / max(peak, 0.0001));
}

// Lays the park's fog over a colour. Close by it thickens like the engine's fog, so land and
// a post before it agree at the rim. The layer is low and local: it stops growing with
// distance, and a line of sight that climbs leaves it.
const float PARK_FOG_M = 1600.0;

vec3 under_park_fog(vec3 c, vec3 toward, float far_m) {
	float full = 1.0 - exp(-far_m / PARK_FOG_M);
	float thick = park_fog * PARK_FOG_M * full * exp(-7.0 * full * max(toward.y, 0.0));
	vec3 fog = park_fog_colour + park_fog_sun * pow(max(dot(toward, park_sun_way), 0.0), 8.0);
	return mix(fog, c, exp(-thick));
}
