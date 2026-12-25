shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

// The same bell, thinned as one with the mast it hangs on.
#include "res://src/world/guide_bumper.gdshaderinc"

instance uniform float hoop_alpha = 1.0;

void fragment() {
	Bell b = bell(v_col, v_is_amber);
	ALBEDO = b.albedo;
	ROUGHNESS = b.rough;
	METALLIC = b.metal;
	EMISSION = b.glow;
	ALPHA = clamp(hoop_alpha, 0.0, 1.0);
}
