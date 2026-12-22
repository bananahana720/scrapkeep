shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

// The top of the cloud sea. Its height moves in the vertex stage, its light in each pixel.
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0);
uniform float sun_energy = 1.5;
uniform vec3 sky_colour : source_color = vec3(0.6, 0.7, 0.85);
uniform float sky_energy = 0.4;
#include "res://assets/shaders/far_air.gdshaderinc"
#include "res://assets/shaders/far_depth.gdshaderinc"
#include "res://assets/shaders/far_cloud.gdshaderinc"

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place.y = sea_level + sea_top(place.xz, TIME, 130.0);
	POSITION = far_place(VIEW_MATRIX * vec4(place, 1.0), PROJECTION_MATRIX);
}

void fragment() {
	float pixel = length(fwidth(place.xz)) * 0.5;
	float e = max(9.0, pixel * 1.5);
	float here = sea_top(place.xz, TIME, pixel);
	vec3 n = normalize(vec3(here - sea_top(place.xz + vec2(e, 0.0), TIME, pixel), e * 1.25,
			here - sea_top(place.xz + vec2(0.0, e), TIME, pixel)));
	vec3 toward = normalize(place - CAMERA_POSITION_WORLD);
	// Light soaks through cloud, so the shaded side stays bright and rims glow against the sun.
	float wrap = clamp((dot(n, sun_way) + 0.42) / 1.42, 0.0, 1.0);
	float through_edge = pow(max(dot(toward, sun_way), 0.0), 6.0) * pow(1.0 - max(dot(n, -toward), 0.0), 2.0);
	float hollow = smoothstep(-70.0, 70.0, here);
	vec3 c = sun_colour * sun_energy * (0.85 * wrap * wrap + 0.9 * through_edge) * mix(0.55, 1.0, hollow)
			+ sky_colour * sky_energy * mix(0.75, 1.15, hollow);
	vec3 through = air_through(CAMERA_POSITION_WORLD, place);
	ALBEDO = 0.62 * c * through + air_light(toward) * (1.0 - through);
}
