shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

// The great works on Camp's horizon, in the same air as the far land they stand on.
#include "res://assets/shaders/far_air.gdshaderinc"
#include "res://assets/shaders/far_depth.gdshaderinc"

uniform vec3 home = vec3(0.0);
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.85, 0.65);
uniform float sun_energy = 1.5;
uniform vec3 sky_colour : source_color = vec3(0.55, 0.62, 0.80);
uniform float sky_energy = 0.4;

varying vec3 place;
varying vec3 way;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - home;
	way = NORMAL;
	POSITION = far_place(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), PROJECTION_MATRIX);
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD - home;
	vec3 toward = normalize(place - eye);
	vec3 n = normalize(way);
	vec3 seen = COLOR.rgb * (sky_colour * sky_energy * (0.75 + 0.25 * n.y) + sun_colour * sun_energy * max(dot(n, sun_way), 0.0));
	vec3 through = air_through(eye, place);
	ALBEDO = under_park_fog(seen * through + air_light(toward) * (1.0 - through), toward, distance(eye, place));
}
