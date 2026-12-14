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
	imprint = vec4(INSTANCE_CUSTOM.x, 1.0 - smoothstep(0.24, 1.0, age), INSTANCE_CUSTOM.zw);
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
	float arc = s + along.w + imprint.x;
	float lateral = dot(offset, across);
	float d = abs(lateral) + 0.017 * sin(arc * 12.0 + lateral * 4.0);
	float shoulder = 1.0 - smoothstep(0.36, 0.63, d);
	float groove = 1.0 - smoothstep(0.024, 0.088, abs(d - 0.37));
	float ridge = 1.0 - smoothstep(0.018, 0.085, abs(d - 0.49));
	// A sunlit lip on the leading edge of each diagonal impression.
	float tooth = fract(arc / pitch + d * 0.39 + lateral * 0.07);
	float tread = 1.0 - smoothstep(0.30, 0.47, d);
	float cut = (1.0 - smoothstep(0.042, 0.115, abs(tooth - 0.44))) * tread;
	float lip = (1.0 - smoothstep(0.015, 0.067, abs(tooth - 0.56))) * tread;
	float pressure = shoulder * 0.23 + groove * 0.30 + cut * 0.41;
	float raised = max(ridge, lip);
	float coverage = step(abs(s), along.w) * (1.0 - smoothstep(0.06, 0.24, height));
	vec3 mark = mix(vec3(0.028, 0.011, 0.007), vec3(0.62, 0.32, 0.14), raised);
	float ink = pressure + raised * 0.19;
	// The finish and load belong to the original contact, even after a boundary crossing.
	float chatter = smoothstep(-0.68, 0.18, sin(arc * 19.0 + lateral * 7.0) + cos(arc * 37.0));
	if (kind == SLICK) {
		ink *= mix(0.65 + 0.30 * chatter, 1.0, cut);
	} else if (kind == TAILINGS) {
		mark = mix(vec3(0.044, 0.010, 0.006), vec3(0.72, 0.24, 0.06), raised);
		ink += groove * 0.12 + cut * 0.06;
	} else if (kind == BASALT || kind == CINDER || kind == METAL) {
		// Narrow, intermittent scrapes on stone. Hot slag leaves a broken orange seam.
		float scratch = (groove + 0.45 * ridge) * (0.33 + 0.67 * chatter);
		mark = kind == CINDER ? vec3(1.0, 0.21, 0.022) : vec3(0.59, 0.49, 0.38);
		ink = scratch * (kind == CINDER ? 0.81 : 0.40);
	} else if (kind == CLOUD || kind == WATER) {
		// The tips of the V open as the wake ages.
		float rim = abs(d - (0.26 + 0.24 * (1.0 - imprint.y)));
		float foam = (1.0 - smoothstep(0.02, 0.14, rim)) * (0.42 + 0.58 * chatter);
		mark = kind == CLOUD ? vec3(0.83, 0.95, 1.0) : vec3(0.44, 0.92, 1.0);
		ink = foam * (kind == CLOUD ? 0.40 : 0.84) + shoulder * 0.08;
	}
	ALBEDO = mark;
	ALPHA = min(0.93, ink * (1.0 + 0.38 * imprint.w)) * coverage * imprint.y;
}
