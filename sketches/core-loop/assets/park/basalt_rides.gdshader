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
	#include "res://assets/park/sinkhole_strata.gdshaderinc"
	// Keep warm iron stains and the bright edge marks on the riding line.
	float rust = smoothstep(0.022, 0.092, COLOR.r - COLOR.b);
	vec3 tint = mix(vec3(1.0), vec3(1.47, 0.79, 0.52), 0.68 * rust);
	float paint = smoothstep(0.18, 0.47, max(COLOR.r, max(COLOR.g, COLOR.b)));
	ALBEDO = mix(ALBEDO * tint, COLOR.rgb, paint);
}
