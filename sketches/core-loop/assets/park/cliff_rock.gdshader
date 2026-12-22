shader_type spatial;
render_mode cull_back;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	// Broken edges stay hard. Faces that lie almost alike flow into each other.
	vec3 face = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	face *= sign(dot(face, VIEW));
	NORMAL = normalize(mix(face, NORMAL, smoothstep(0.80, 0.94, dot(face, NORMAL))));
	ALBEDO = vec3(0.36) * mix(0.45, 1.0, COLOR.r);
	AO = COLOR.r;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
