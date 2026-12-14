shader_type spatial;
render_mode unshaded, cull_front, blend_add, depth_draw_never, depth_test_disabled, fog_disabled;
#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying vec3 eye;
varying vec3 back;

void vertex() {
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	back = VERTEX;
}

void fragment() {
	// Clip a ray through the ellipsoid to the first opaque surface, including when inside it.
	vec3 ray = (back - eye) / length(VERTEX);
	float stretch = 1.0 / dot(ray, ray);
	float middle = -dot(eye, ray) * stretch;
	vec3 nearest = eye + ray * middle;
	float radial = max(0.0, 1.0 - dot(nearest, nearest));
	float span = sqrt(radial * stretch);
	float z = texture(scene_depth, SCREEN_UV).r;
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float start = max(0.0, middle - span);
	float stop = min(length(surface.xyz) / max(surface.w, .00001), middle + span);
	float thickness = max(stop - start, 0.0);
	vec3 p = eye + ray * (start + thickness * .5);
	float gaps = env_noise2(p.xz * vec2(13.0, 1.6));
	float haze = env_noise2(p.xy * 3.0 + TIME * vec2(.085, .025));
	ALBEDO = vec3(1.0, .61, .32);
	ALPHA = min(thickness * .022, .4) * radial * (.34 + gaps + .36 * haze) * smoothstep(-.85, .35, p.y);
}
