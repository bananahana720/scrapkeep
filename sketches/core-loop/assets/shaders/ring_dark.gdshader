shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back;
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Takes the light out of the ring of a cable that takes nobody, its own glow too. It opens before the lens where the ring does.
uniform float left : hint_range(0.0, 1.0) = 0.2;

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	ALBEDO = vec3(left);
}
