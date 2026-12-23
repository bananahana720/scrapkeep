shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back, shadows_disabled;

// The sky in the glass of a pilot's ball: a curved window high on the left, a faint echo low on the right. Both stand still on the screen.
uniform vec3 sky : source_color = vec3(0.80, 0.90, 0.96);
uniform float strength = 0.26;

float pane(vec2 at, vec2 toward, float near, float far, float half_angle) {
	float out_by = length(at);
	float beside = acos(clamp(dot(at / max(out_by, 0.001), toward), -1.0, 1.0));
	return smoothstep(near, near + 0.07, out_by) * (1.0 - smoothstep(far - 0.05, far, out_by)) * (1.0 - smoothstep(half_angle * 0.55, half_angle, beside));
}

void fragment() {
	vec2 at = NORMAL.xy;
	float high = pane(at, vec2(-0.669, 0.743), 0.70, 0.93, 0.62);
	float low = pane(at, vec2(0.643, -0.766), 0.80, 0.92, 0.50);
	ALBEDO = sky * strength * (high + 0.35 * low);
}
