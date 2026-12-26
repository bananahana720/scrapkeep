shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, unshaded;

// Writes the nearest outer-surface depth of a fading hoop without touching colour,
// so inner bolts and recessed strips never bleed through when the colour pass blends.
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
