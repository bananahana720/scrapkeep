shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

// The lake behind the dam, seen from hundreds of metres off: sky on a dark, wind-roughened sheet.
uniform vec3 deep_colour : source_color = vec3(0.045, 0.13, 0.145);
#include "res://assets/shaders/far_air.gdshaderinc"
#include "res://assets/shaders/far_depth.gdshaderinc"

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = far_place(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), PROJECTION_MATRIX);
}

float gust(vec2 p) {
	return sin(p.x * 0.0061 + 1.7 * sin(p.y * 0.0043)) * sin(p.y * 0.0087 + 1.3 * sin(p.x * 0.0037));
}

void fragment() {
	vec3 toward = normalize(place - CAMERA_POSITION_WORLD);
	float rough = 0.5 + 0.5 * gust(place.xz + TIME * vec2(3.0, 1.0));
	float edge = pow(1.0 - clamp(-toward.y, 0.0, 1.0), 5.0);
	// Waves tip the mirror up, so far water shows the sky well above the horizon.
	vec3 back = normalize(vec3(toward.x, -toward.y + mix(0.10, 0.30, rough), toward.z));
	vec3 sky = textureLod(sky_light, sky_uv(back), 0.0).rgb * sky_level;
	vec3 c = mix(deep_colour * sky_level, sky, (0.03 + 0.80 * edge) * mix(0.95, 0.72, rough));
	vec3 through = air_through(CAMERA_POSITION_WORLD, place);
	ALBEDO = c * through + air_light(toward) * (1.0 - through);
}
