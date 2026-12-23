shader_type spatial;
render_mode unshaded, depth_draw_never;
uniform vec4 gold : source_color;
void fragment() {
	float radius = length(UV * 2.0 - 1.0);
	ALBEDO = gold.rgb;
	ALPHA = 0.5 * (1.0 - smoothstep(0.25, 1.0, radius));
}
