shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Whole. Near the lens and before the ball it wears its thin twin (hoop_fade.gd).
#include "res://src/world/guide_bumper.gdshaderinc"

void fragment() {
	Bell b = bell(v_col, v_is_amber);
	ALBEDO = b.albedo;
	ROUGHNESS = b.rough;
	METALLIC = b.metal;
	EMISSION = b.glow;
}
