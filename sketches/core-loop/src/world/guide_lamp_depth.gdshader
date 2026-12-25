shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, unshaded;

// The depth of the thinned lamps alone, so that nothing of their inside shows (see hoop_fade_depth).
#define LAMP_AWAY(gone) (gone <= 0.0 || gone > 0.98)
#include "res://src/world/guide_lamp.gdshaderinc"

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
