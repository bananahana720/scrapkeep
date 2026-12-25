shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode write, compare_always, 0;

// Draws nothing. It takes back what lens_line_mask.gdshader has marked, once the line is drawn: the next machine's line
// may go right across this one.

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
