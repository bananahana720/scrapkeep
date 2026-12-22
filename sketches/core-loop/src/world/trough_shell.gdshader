shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	// Fronts face out. Only a wall between the camera and the ball fades, never the one being ridden.
	if (FRONT_FACING && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
}
