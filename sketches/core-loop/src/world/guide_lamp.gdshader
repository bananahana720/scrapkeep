shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Whole. A lamp near the lens or before the ball is drawn by its thin twin instead (lamp_fade.gd).
#define LAMP_AWAY(gone) (gone > 0.0)
#include "res://src/world/guide_lamp.gdshaderinc"

void fragment() {
	Lamp l = lamp(v_is_bulb, v_along);
	ALBEDO = l.albedo;
	ROUGHNESS = l.rough;
	METALLIC = l.metal;
	EMISSION = l.glow;
}
