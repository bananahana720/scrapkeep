shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, blend_mix, depth_draw_always;

// The top of the cloud sea. Its height moves in the vertex stage, its light in each pixel.
// Stone standing in it is lost over the first metres of cloud, not cut off at a line.
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
const float CLOUD_THICK_M = 22.0;
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0);
uniform float sun_energy = 1.5;
uniform vec3 sky_colour : source_color = vec3(0.6, 0.7, 0.85);
uniform float sky_energy = 0.4;
#include "res://assets/shaders/bank_within.gdshaderinc"
#include "res://assets/shaders/far_air.gdshaderinc"
#include "res://assets/shaders/far_depth.gdshaderinc"
#include "res://assets/shaders/far_cloud.gdshaderinc"

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	place.y = sea_level + sea_top(place.xz, TIME);
	POSITION = far_place(VIEW_MATRIX * vec4(place, 1.0), PROJECTION_MATRIX);
}

void fragment() {
	float pixel = length(fwidth(place.xz)) * 0.4;
	vec4 here = sea_at(place.xz, TIME, pixel);
	vec3 n = normalize(vec3(here.x, 0.5 * sqrt(max(0.05, 1.0 - 4.0 * dot(here.xy, here.xy))), here.y));
	vec3 toward = normalize(place - CAMERA_POSITION_WORLD);
	// Heads between here and a low sun throw soft shade.
	vec2 flat_way = normalize(sun_way.xz + 0.0001);
	float climb = max(sun_way.y, 0.05) / max(length(sun_way.xz), 0.1);
	float hidden = 0.0;
	for (int i = 0; i < 4; i++) {
		float reach = 45.0 * exp2(float(i));
		float over = sea_at(place.xz + flat_way * reach, TIME, max(pixel, reach * 0.25)).z - here.z - reach * climb;
		hidden = max(hidden, over / (14.0 + 0.22 * reach));
	}
	float lit = 1.0 - 0.8 * smoothstep(0.0, 1.0, hidden);
	// Light soaks through cloud, so the shaded side stays bright and rims glow against the sun.
	float wrap = clamp((dot(n, sun_way) + 0.35) / 1.35, 0.0, 1.0);
	float glow = pow(max(dot(toward, sun_way), 0.0), 5.0) * pow(1.0 - max(dot(n, -toward), 0.0), 2.0);
	vec3 c = cloud_light(sun_colour * sun_energy, sky_colour * sky_energy * (0.45 + 0.65 * here.w),
			(0.72 * wrap + 0.40 * glow) * lit + 0.10 * here.w);
	vec3 through = air_through(CAMERA_POSITION_WORLD, place);
	ALBEDO = under_park_fog(c * through + air_light(toward) * (1.0 - through), toward, distance(CAMERA_POSITION_WORLD, place));
	vec3 view = (VIEW_MATRIX * vec4(place, 1.0)).xyz;
	float to_here = distance(CAMERA_POSITION_WORLD, place);
	float through_m = far_behind(textureLod(scene_depth, SCREEN_UV, 0.0).r, SCREEN_UV, view, PROJECTION_MATRIX, INV_PROJECTION_MATRIX) - to_here;
	// On an outline one depth is kept for stone and sky together, so the cloud there would thin out and the sky behind it
	// shine through as a white dot. Where stone stands before the cloud in this pixel or beside it, the deepest one counts.
	if (through_m < 3.0 * CLOUD_THICK_M) {
		vec2 step_uv = 1.0 / vec2(textureSize(scene_depth, 0));
		float nearest = 0.0;
		float deepest = 1.0;
		for (int i = 0; i < 9; i++) {
			float one = textureLod(scene_depth, SCREEN_UV + vec2(float(i % 3 - 1), float(i / 3 - 1)) * step_uv, 0.0).r;
			nearest = max(nearest, one);
			deepest = min(deepest, one);
		}
		if (far_behind(nearest, SCREEN_UV, view, PROJECTION_MATRIX, INV_PROJECTION_MATRIX) < to_here) {
			through_m = far_behind(deepest, SCREEN_UV, view, PROJECTION_MATRIX, INV_PROJECTION_MATRIX) - to_here;
		}
	}
	ALPHA = 1.0 - exp(-max(through_m, 0.0) / CLOUD_THICK_M);
	ALBEDO = behind_bank(ALBEDO, VERTEX, INV_VIEW_MATRIX);
}
