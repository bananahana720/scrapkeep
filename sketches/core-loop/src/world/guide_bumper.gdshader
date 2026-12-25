shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://src/world/guide_bumper.gdshaderinc"

// Below 0: no mast holds this bell. One on a mast thins with the mast (hoop_fade.gd) and is never cut.
instance uniform float hoop_alpha = -1.0;

void fragment() {
	// A bell without a mast gives way like the cable it ends, so it never covers the ball that arrives.
	if (hoop_alpha < 0.0 && !IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	Bell b = bell(v_col, v_is_amber);
	ALBEDO = b.albedo;
	ROUGHNESS = b.rough;
	METALLIC = b.metal;
	EMISSION = b.glow;
}
