shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled;

// The cloud from inside, laid over the whole picture while the lens is under its top. What stands close stays clear,
// what stands far sinks into it, and the way up is always the bright one.
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0);
uniform float sun_energy = 1.5;
uniform vec3 sky_colour : source_color = vec3(0.6, 0.7, 0.85);
uniform float sky_energy = 0.4;
#include "res://assets/shaders/far_depth.gdshaderinc"
#include "res://assets/shaders/far_cloud.gdshaderinc"

// After this many metres a third of what stands there is left.
const float CLEAR_M = 60.0;
// The lens slips under the top over this much height, so nothing jumps.
const float EDGE_M = 5.0;

varying flat float top;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
	top = sea_level + sea_top(CAMERA_POSITION_WORLD.xz, TIME);
}

// Thicker and thinner shreds hang in the world, so a fall can be seen even where nothing solid is near.
float shreds(vec3 at) {
	return textureLod(sea_shape, vec3(vec2(at.x + 0.6 * at.z, at.y + 0.3 * at.x) / 420.0, 2.0), 2.0).r;
}

void fragment() {
	vec4 lens = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 seen = normalize(lens.xyz / lens.w);
	vec3 toward = normalize((INV_VIEW_MATRIX * vec4(seen, 0.0)).xyz);
	float under = top - CAMERA_POSITION_WORLD.y;
	float way = far_behind(textureLod(scene_depth, SCREEN_UV, 0.0).r, SCREEN_UV, seen, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	if (toward.y > 0.001) {
		way = min(way, max(under, 0.0) / toward.y);
	}
	float thick = 0.55 + 0.5 * shreds(CAMERA_POSITION_WORLD + toward * 16.0) + 0.5 * shreds(CAMERA_POSITION_WORLD + toward * 45.0);
	float up = 0.5 + 0.5 * toward.y;
	float bright = mix(0.40, 0.98, up * up) * exp(-max(under, 0.0) / 220.0) + 0.16 * pow(max(dot(toward, sun_way), 0.0), 6.0);
	ALBEDO = cloud_light(sun_colour * sun_energy, sky_colour * sky_energy * mix(0.6, 1.1, up), bright * mix(1.12, 0.88, clamp(thick - 0.55, 0.0, 1.0)));
	ALPHA = (1.0 - exp(-way * thick / CLEAR_M)) * smoothstep(0.0, EDGE_M, under);
}
