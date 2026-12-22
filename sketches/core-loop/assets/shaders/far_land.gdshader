shader_type spatial;
render_mode ambient_light_disabled, fog_disabled, shadows_disabled, specular_disabled, cull_back;

// Land beyond a park's edge, 0.8 to 12 km out. Slopes, sun shadow and open sky come
// from maps made with the heights (tools/far_land.py). The lens clips at 2.4 km, so
// depth beyond 1.6 km is squeezed into what is left. Outlines are not moved.
uniform sampler2D form : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float half_m = 3072.0;
uniform vec3 sun_colour : source_color = vec3(1.0, 0.85, 0.65);
uniform float sun_energy = 1.5;
uniform vec3 sky_colour : source_color = vec3(0.55, 0.62, 0.80);
uniform float sky_energy = 0.4;
uniform vec3 bounce_colour : source_color = vec3(0.75, 0.45, 0.30);
#include "res://assets/shaders/far_air.gdshaderinc"

varying vec3 place;

const float KEEP_M = 1600.0;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION = PROJECTION_MATRIX * seen;
	float deep = -seen.z;
	if (deep > KEEP_M) {
		vec4 last = PROJECTION_MATRIX * vec4(0.0, 0.0, -KEEP_M, 1.0);
		POSITION.z = last.z / last.w * (KEEP_M / deep) * POSITION.w;
	}
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

void fragment() {
	vec4 map = texture(form, place.xz / (2.0 * half_m) + 0.5);
	vec3 n;
	n.xz = map.rg * 2.0 - 1.0;
	n.y = sqrt(max(0.02, 1.0 - dot(n.xz, n.xz)));
	n = normalize(n);
	float steep = 1.0 - n.y;
	float face = smoothstep(0.16, 0.42, steep);
	// Beds run level through every cliff.
	float y = place.y + 5.0 * (grain(place.xz * 0.004) - 0.5);
	float thin = max(fwidth(y), 0.001);
	float bed = 0.0;
	bed += (hash(vec2(floor(y / 13.0), 3.0)) - 0.5) * 1.0;
	bed += (hash(vec2(floor(y / 3.7), 7.0)) - 0.5) * 0.8 * (1.0 - smoothstep(1.2, 3.7, thin));
	vec3 rock = mix(vec3(0.36, 0.155, 0.085), vec3(0.62, 0.35, 0.215), clamp(0.5 + 0.75 * bed, 0.0, 1.0));
	float mottled = grain(place.xz * 0.021) * 0.5 + grain(place.xz * 0.0053) * 0.5;
	vec3 sand = mix(vec3(0.50, 0.265, 0.155), vec3(0.66, 0.44, 0.29), mottled);
	// Sage and juniper in the flats, seen as a dull green-grey stain.
	sand = mix(sand, vec3(0.255, 0.245, 0.155), 0.5 * smoothstep(0.45, 0.75, grain(place.xz * 0.011 + 40.0)) * (1.0 - face));
	vec3 base = mix(sand, rock, face);
	float sun = smoothstep(0.42, 0.58, map.b) * max(dot(n, air_sun), 0.0);
	float open = map.a * (0.62 + 0.38 * n.y);
	vec3 light = sun_colour * sun_energy * sun + sky_colour * sky_energy * open
			+ bounce_colour * sun_colour * sun_energy * 0.10 * map.a * (1.0 - n.y * 0.7);
	vec3 toward = normalize(place - CAMERA_POSITION_WORLD);
	vec3 through = air_through(CAMERA_POSITION_WORLD, place);
	ALBEDO = vec3(0.0);
	EMISSION = base * light * through + air_light(toward) * (1.0 - through);
}
