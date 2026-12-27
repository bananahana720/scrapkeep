shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode write, compare_always, 96;

// Draws nothing. It marks where a machine right before the lens stands, for the line round it (lens_line.gdshader).

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
