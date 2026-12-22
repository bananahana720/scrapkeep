// What the far pillars and the trees on them share: the block of distances to the stone, its shade and its light.
uniform sampler3D solid : filter_linear, repeat_disable;
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.85, 0.65);
uniform float sun_energy = 1.5;
uniform vec3 sky_colour : source_color = vec3(0.55, 0.62, 0.80);
uniform float sky_energy = 0.4;
uniform vec3 fill_way = vec3(0.0, 1.0, 0.0);
uniform vec3 fill_colour : source_color = vec3(0.55, 0.72, 0.89);
uniform float fill_energy = 0.0;
#include "res://assets/shaders/far_air.gdshaderinc"
#include "res://assets/shaders/far_depth.gdshaderinc"
#include "res://assets/shaders/far_cloud.gdshaderinc"

// As in tools/far_pillar.py.
const vec3 VOLUME_M = vec3(153.6, 409.6, 153.6);
const float FOOT = -70.0;
const float REACH = 8.0;

// Metres into the stone at a place in the pillar's own block, up to REACH either way.
float depth_at(vec3 p) {
	vec3 at = vec3(p.x, p.y - FOOT, p.z) / VOLUME_M + vec3(0.5, 0.0, 0.5);
	return (textureLod(solid, at.xzy, 0.0).r - 0.5) * 2.0 * REACH;
}

// Its own shade: walk toward the sun and keep the narrowest pass.
float sun_reaches(vec3 from, vec3 way, int steps) {
	float lit = 1.0;
	float walk = 2.2;
	for (int i = 0; i < steps; i++) {
		float clear = -depth_at(from + way * walk);
		lit = min(lit, 0.5 + clear / (0.05 * walk + 0.5));
		walk += clamp(clear, 1.6 + 0.12 * walk, 14.0);
	}
	lit = clamp(lit, 0.0, 1.0);
	return lit * lit * (3.0 - 2.0 * lit);
}

// The cloud below is a second sky: bright, and lit by the same sun.
vec3 open_light(vec3 n) {
	vec3 sky = sky_colour * sky_energy;
	vec3 below = 0.16 * sun_colour * sun_energy * max(sun_way.y, 0.12) + 0.45 * sky;
	vec3 c = mix(below, sky, 0.5 + 0.5 * n.y) + fill_colour * fill_energy * max(dot(n, fill_way), 0.0);
	// Shade up here is a cool grey, never blue: most of its light has been through cloud.
	return mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, 0.75);
}

// Cloud laps against whatever stands in it and thins out above its own top. Then comes the air.
vec3 seen_from_afar(vec3 c, vec3 place, vec3 eye, float t) {
	vec3 toward = normalize(place - eye);
	vec3 through = air_through(eye, place);
	float over = place.y - sea_level - sea_top(place.xz, t);
	over -= 26.0 * world_patch(vec2(dot(place.xz, vec2(0.7, 0.7)) / 60.0 - 0.05 * t, place.y / 24.0)) - 8.0;
	c = mix(cloud_light(sun_colour * sun_energy, sky_colour * sky_energy, 0.30), c, 1.0 - exp(-max(over, 0.0) / 14.0));
	return under_park_fog(c * through + air_light(toward) * (1.0 - through), toward, distance(eye, place));
}
