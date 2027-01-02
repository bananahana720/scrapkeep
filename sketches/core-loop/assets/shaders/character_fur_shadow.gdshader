shader_type spatial;
render_mode cull_back;

#include "res://assets/shaders/character_surface.gdshaderinc"

// Fur as its shadow sees it: one closed coat, this far up the hairs, in place of all the layers.
uniform sampler2D fur_flow : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform float height = 0.5;
uniform vec3 drift = vec3(0.0);
uniform vec3 middle = vec3(0.0);
uniform float reach = 0.0;

void vertex() {
	VERTEX += chr_hair(textureLod(fur_flow, UV, 0.0), height, NORMAL, TANGENT, BINORMAL, drift).offset;
	VERTEX = chr_inside(VERTEX, MODEL_MATRIX, middle, reach);
}
