shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// Warm light that stands over the hub when something below beats: bright at the floor, soft at both edges.
uniform vec4 tint : source_color = vec4(1.0, 0.72, 0.3, 1.0);
uniform float glow = 0.0;

void fragment() {
	float edge = abs(dot(normalize(NORMAL), normalize(VIEW)));
	ALBEDO = tint.rgb;
	ALPHA = clamp(COLOR.a * COLOR.a * edge * edge * glow, 0.0, 1.0);
}
