shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always;

// Black water a finger deep that mirrors what hangs over it. The mirror is a picture drawn by a second camera under the
// surface, see still_lake.gd. A wave turns the sight line, so the picture breaks where the water moves.
#include "res://assets/shaders/still_lake.gdshaderinc"

uniform sampler2D mirror : repeat_disable, filter_linear;
uniform sampler2D bed : hint_depth_texture, repeat_disable, filter_nearest;
uniform float mirror_gain = 5.0;
uniform float shallow_m = 0.10;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 mirrored(vec3 from, vec3 ray, float reach, mat4 projection) {
	vec4 clip = projection * vec4(from + ray * reach, 1.0);
	vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
	return textureLod(mirror, vec2(1.0 - uv.x, uv.y), 0.0).rgb;
}

void fragment() {
	vec2 at = place.xz;
	float pixel = max(length(dFdx(at)), length(dFdy(at)));
	vec3 stir = lake_stir(at, min(pixel, 1.2));
	vec3 up = mat3(VIEW_MATRIX) * normalize(vec3(-stir.x, 1.0, -stir.y));
	vec3 flat_up = VIEW_MATRIX[1].xyz;
	float facing = clamp(dot(VIEW, up), 0.0, 1.0);
	// A little stronger than clean water at steep angles, so the sky under the ball does not go out.
	float shine = 0.05 + 0.95 * pow(1.0 - facing, 4.0);

	// The mirrored sight line, folded back below the surface where the second camera's picture lies.
	vec3 ray = reflect(-VIEW, up);
	ray = ray - 2.0 * dot(ray, flat_up) * flat_up;
	float climb = max(-dot(ray, flat_up), 0.03);
	float reach = min(8.5 / climb, 160.0);
	float smear = min(length(stir.xy), 0.5) * smoothstep(0.02, 0.4, pixel) * 0.35;
	vec3 seen = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		seen += mirrored(VERTEX, normalize(ray + flat_up * smear * (float(i) - 2.0) * 0.5), reach, PROJECTION_MATRIX);
	}
	seen *= 0.2 * mirror_gain;

	vec4 under = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(bed, SCREEN_UV, 0.0).r, 1.0);
	float deep = (VERTEX.z - under.z / under.w) / max(-normalize(VERTEX).z, 0.05) * dot(VIEW, flat_up);
	vec3 dark = vec3(0.0035, 0.0040, 0.0042);
	ALBEDO = dark + seen * shine + vec3(0.16, 0.15, 0.13) * stir.z * 0.5;
	ALPHA = smoothstep(0.0, shallow_m * 0.8, deep);
}
