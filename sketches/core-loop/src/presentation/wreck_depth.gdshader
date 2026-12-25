shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled;
// Paints nothing and writes how near the outer side is. What is painted after it shows that side only.

void fragment() {
	ALPHA = 0.0;
}
