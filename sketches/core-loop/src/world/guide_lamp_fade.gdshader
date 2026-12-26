shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

// The same lamp, thinned as one piece.
#define LAMP_AWAY(gone) (gone <= 0.0 || gone > 0.98)
#include "res://src/world/guide_lamp.gdshaderinc"

void fragment() {
	Lamp l = lamp(v_is_bulb, v_along);
	ALBEDO = l.albedo;
	ROUGHNESS = l.rough;
	METALLIC = l.metal;
	EMISSION = l.glow;
	ALPHA = 1.0 - v_gone;
}
