shader_type spatial;
stencil_mode write, compare_always, 128;

#include "res://assets/shaders/character_surface.gdshaderinc"

// A lamp on a pilot: a milky glass tube that is still there when its light goes out.
uniform vec3 light : source_color = vec3(0.30, 0.92, 0.82);
uniform vec3 glass : source_color = vec3(0.10, 0.26, 0.25);
uniform float shine = 0.45;
uniform vec3 middle = vec3(0.0);
uniform float reach = 0.0;

void vertex() {
	VERTEX = chr_inside(VERTEX, MODEL_MATRIX, middle, reach);
}

void fragment() {
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = glass;
	EMISSION = mix(light, vec3(1.0), 0.35 * face * face * clamp(shine, 0.0, 1.0)) * shine * (0.55 + 0.75 * face);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
