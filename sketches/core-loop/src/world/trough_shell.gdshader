shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
}
