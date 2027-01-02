shader_type spatial;
stencil_mode write, compare_always, 128;

#include "res://assets/shaders/character_surface.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.20, 0.50, 0.45);
uniform vec3 middle = vec3(0.0);
uniform float reach = 0.0;

void vertex() {
	VERTEX = chr_inside(VERTEX, MODEL_MATRIX, middle, reach);
}

void fragment() {
	float smear = chr_noise(UV * 9.0) * 0.6 + chr_noise(UV * 31.0) * 0.4;
	ALBEDO = tint * (0.6 + 0.6 * smear);
	ROUGHNESS = mix(0.04, 0.22, smoothstep(0.45, 0.85, smear));
	SPECULAR = 0.9;
	CLEARCOAT = 0.8;
	CLEARCOAT_ROUGHNESS = 0.04;
}
