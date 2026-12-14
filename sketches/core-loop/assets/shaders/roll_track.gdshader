shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, depth_test_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float pitch;
instance uniform float clock;
varying flat vec3 centre;
varying flat vec3 across;
varying flat vec3 up;
varying flat vec4 along;
varying flat vec2 imprint;

void vertex() {
	centre = MODELVIEW_MATRIX[3].xyz;
	across = MODELVIEW_MATRIX[0].xyz;
	up = MODELVIEW_MATRIX[1].xyz;
	vec3 span = MODELVIEW_MATRIX[2].xyz;
	float metres = length(span);
	along = vec4(span / metres, metres * 0.5);
	float age = clock - INSTANCE_CUSTOM.y;
	imprint = vec2(INSTANCE_CUSTOM.x, 1.0 - smoothstep(0.24, 1.0, age));
	if (age >= 1.0) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).r;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 offset = hit.xyz / max(0.00001, hit.w) - centre;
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
	ALBEDO = mix(vec3(0.028, 0.011, 0.007), vec3(0.62, 0.32, 0.14), raised);
	ALPHA = (pressure + raised * 0.19) * coverage * imprint.y;
}
