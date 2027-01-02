shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;

uniform vec3 core_color : source_color = vec3(0.95, 0.98, 1.0);
uniform vec3 arc_color : source_color = vec3(0.55, 0.94, 0.85);
uniform float fade_alpha = 1.0;
uniform float energy = 3.2;

void fragment() {
	float pulse = 0.86 + 0.14 * sin(TIME * 28.0 + UV.y * 18.0);
	float edge = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	vec3 col = mix(arc_color, core_color, smoothstep(0.15, 0.85, edge));
	ALBEDO = col * energy * pulse;
	ALPHA = clamp(fade_alpha * (0.55 + 0.45 * edge), 0.0, 1.0);
}
