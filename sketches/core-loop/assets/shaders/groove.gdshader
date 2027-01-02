shader_type spatial;
// The bed the great ball rolls in, as a skin on the ground. UV is in metres: x across from the middle, y along.
#include "res://assets/shaders/groove.gdshaderinc"

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	Groove bed = groove(UV, at, max(length(dFdx(at)), length(dFdy(at))) + 0.004);
	if (bed.there < 0.5) {
		discard;
	}
	ALBEDO = bed.albedo;
	METALLIC = bed.metal;
	ROUGHNESS = bed.rough;
	SPECULAR = 0.4;
}
