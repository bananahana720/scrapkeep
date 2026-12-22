shader_type spatial;
#include "res://assets/shaders/chase_clearance.gdshaderinc"
uniform vec4 dye : source_color;
uniform float eye_radius;
uniform float inner_light;
varying float throat;

void vertex() {
	throat = clamp((eye_radius - length(VERTEX.xy)) / 1.5, 0.0, 1.0);
}

void fragment() {
	if (!IN_SHADOW_PASS && (length(VERTEX) < 10.0 || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) {
		discard;
	}
	ALBEDO = dye.rgb * COLOR.rgb;
	ROUGHNESS = 0.8;
	EMISSION = ALBEDO * 0.14;
	if (eye_radius > 0.0) {
		METALLIC = 0.68;
		ROUGHNESS = mix(0.78, 0.22, throat);
		EMISSION += vec3(1.0, 0.51, 0.14) * inner_light * throat * throat;
	}
}
