shader_type spatial;
#include "res://assets/shaders/chase_clearance.gdshaderinc"
uniform vec4 dye : source_color;
uniform float fray;
void fragment() {
	if (!IN_SHADOW_PASS && (length(VERTEX) < 10.0 || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) {
		discard;
	}
	ALBEDO = mix(dye.rgb, vec3(1.0), fray);
	ROUGHNESS = 0.8;
	EMISSION = ALBEDO * (0.14 + fray * 0.5);
}
