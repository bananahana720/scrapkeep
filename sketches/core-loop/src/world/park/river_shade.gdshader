shader_type spatial;
render_mode cull_disabled, depth_draw_always, shadows_disabled;

// The same river where the dam's shadow lies on all of it. It asks for no shadow, a third of its cost, and takes no sun.
#define WATER_PLAIN
#include "res://src/world/park/river_water.gdshaderinc"

void light() {
	// Of the lights without a place only the sun has a highlight. The fills light the shade too.
	if (!LIGHT_IS_DIRECTIONAL || SPECULAR_AMOUNT <= 0.0) {
		DIFFUSE_LIGHT += mix(BACKLIGHT, vec3(1.0), clamp(dot(NORMAL, LIGHT), 0.0, 1.0)) * ATTENUATION * LIGHT_COLOR / PI;
	}
}
