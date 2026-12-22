shader_type spatial;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

varying vec3 v_vertex;
varying vec3 w_normal;

void vertex() {
	v_vertex = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	// The collapse mesh has no painted ore. Its footprint mark draws separately.
	vec4 color_map = vec4(1.0);
	#include "res://assets/park/pit_strata.gdshaderinc"
}
