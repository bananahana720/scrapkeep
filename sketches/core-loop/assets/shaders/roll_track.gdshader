shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, depth_test_disabled, fog_disabled;

#include "res://assets/shaders/roll_surface.gdshaderinc"

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float pitch;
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
	if (kind == CLOUD || kind == WATER) {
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
	} else {
		float chatter = smoothstep(-0.68, 0.18, sin(arc * 19.0 + lateral * 7.0) + cos(arc * 37.0));
		float groove = 1.0 - smoothstep(0.024, 0.088, abs(d - 0.37));
		float ridge = 1.0 - smoothstep(0.018, 0.085, abs(d - 0.49));
		if (kind == BASALT || kind == CINDER || kind == METAL) {
			// Narrow scrapes on stone. Hot slag leaves a broken orange seam.
			float scratch = (groove + 0.45 * ridge) * (0.33 + 0.67 * chatter);
			mark = kind == CINDER ? vec3(1.0, 0.21, 0.022) : vec3(0.59, 0.49, 0.38);
			ink = scratch * (kind == CINDER ? 0.81 : 0.40);
		} else {
			// A sunlit lip on the leading edge of each diagonal impression.
			float tooth = fract(arc / pitch + d * 0.39 + lateral * 0.07);
			float tread = 1.0 - smoothstep(0.30, 0.47, d);
			float cut = (1.0 - smoothstep(0.042, 0.115, abs(tooth - 0.44))) * tread;
			float lip = (1.0 - smoothstep(0.015, 0.067, abs(tooth - 0.56))) * tread;
			float raised = max(ridge, lip);
			ink = shoulder * 0.23 + groove * 0.30 + cut * 0.41 + raised * 0.19;
			mark = mix(vec3(0.028, 0.011, 0.007), vec3(0.62, 0.32, 0.14), raised);
			if (kind == SLICK) {
				ink *= mix(0.65 + 0.30 * chatter, 1.0, cut);
			} else if (kind == TAILINGS) {
				mark = mix(vec3(0.044, 0.010, 0.006), vec3(0.72, 0.24, 0.06), raised);
				ink += groove * 0.12 + cut * 0.06;
			}
		}
	}
	ALBEDO = mark;
	ALPHA = min(0.93, ink * (1.0 + 0.38 * imprint.w)) * fade;
}
