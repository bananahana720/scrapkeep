shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_front, shadows_disabled, fog_disabled;

// The heat standing in the lower throat: the inside of a tube just within the lining, bright at
// the foot and gone well short of the lip.

#include "res://assets/shaders/world_surface.gdshaderinc"

uniform float motion = 1.0;
uniform float tall = 17.0;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float up = clamp(at.y / tall + 0.5, 0.0, 1.0);
	float bearing = atan(at.x, at.z);
	float tongue = world_patch(vec2(bearing * 5.0, at.y * 0.35 - TIME * 1.1 * motion))
			+ 0.5 * world_patch(vec2(bearing * 13.0, at.y * 0.9 - TIME * 2.3 * motion));
	float heat = (pow(1.0 - up, 2.6) + 0.12 * (1.0 - up)) * (0.55 + 0.6 * tongue);
	ALBEDO = vec3(1.0, 0.36, 0.08) * heat * 0.95;
}
