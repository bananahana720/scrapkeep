shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, depth_test_disabled, fog_disabled;

#include "res://assets/shaders/roll_surface.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
instance uniform float clock;
varying flat vec3 centre;
varying flat vec3 across;
varying flat vec3 up;
varying flat vec4 along;
varying flat vec4 imprint;

void vertex() {
	centre = MODELVIEW_MATRIX[3].xyz;
	vec3 side = MODELVIEW_MATRIX[0].xyz;
	across = side / max(0.00001, dot(side, side));
	up = MODELVIEW_MATRIX[1].xyz;
	vec3 span = MODELVIEW_MATRIX[2].xyz;
	float metres = length(span);
	along = vec4(span / metres, metres * 0.5);
	float age = clock - INSTANCE_CUSTOM.y;
	imprint = vec4(INSTANCE_CUSTOM.x, age, INSTANCE_CUSTOM.zw);
	if (age >= 1.0) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	depth = depth * 2.0 - 1.0;
#endif
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 floor_pos = hit.xyz / max(0.00001, hit.w);
	// Water is translucent. Intersect the camera ray with the skim plane above the bed.
	int kind = int(imprint.z + 0.5);
	if (kind == WATER) {
		float denom = dot(floor_pos, up);
		float plane = dot(centre, up) / min(-0.00001, denom);
		if (plane <= 0.0 || plane > 1.002) {
			discard;
		}
		floor_pos *= plane;
	}
	vec3 offset = floor_pos - centre;
	float s = dot(offset, along.xyz);
	float height = abs(dot(offset, up));
	// The sides of a projected strip can cover much of the screen when the
	// chase camera banks. Reject sky, the shell and outside pixels before paint.
	if (abs(s) > along.w || height >= 0.24) {
		discard;
	}
	float arc = s + along.w + imprint.x;
	float lateral = dot(offset, across);
	float d = abs(lateral) + 0.017 * sin(arc * 12.0 + lateral * 4.0);
	float fade = (1.0 - smoothstep(0.06, 0.24, height)) * (1.0 - smoothstep(0.24, 1.0, imprint.y));
	float shoulder = 1.0 - smoothstep(0.36, 0.63, d);
	vec3 mark;
	float ink;
	// Open the wake as soon as it leaves the contact point. Offset the age
	// along each strip so the two edges stay continuous at chase speed.
	float age = imprint.y + (along.w - s) / 14.0;
	float spread = smoothstep(0.0, 0.25, age);
	float ripple = sin(arc * 5.0 + 2.4 * sign(lateral) + 3.0 * age);
	if (kind == WATER) {
		float rim = abs(d - (0.17 + 0.35 * spread + 0.023 * ripple));
		float crest = 1.0 - smoothstep(0.012, 0.11, rim);
		float froth = (1.0 - smoothstep(0.12, 0.23, rim)) * (0.5 + 0.5 * ripple);
		mark = vec3(0.49, 0.94, 1.0);
		ink = crest * 0.78 + froth * 0.22 + shoulder * 0.07;
	} else {
		float curl = abs(d - (0.21 + 0.21 * spread + 0.085 * ripple));
		float mist = 1.0 - smoothstep(0.01, 0.19, curl);
		mark = vec3(0.83, 0.95, 1.0);
		ink = mist * (0.19 + 0.14 * ripple) + shoulder * 0.045;
	}
	ALBEDO = mark;
	ALPHA = min(0.93, ink * (1.0 + 0.38 * imprint.w)) * fade;
}
