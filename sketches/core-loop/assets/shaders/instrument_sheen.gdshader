shader_type canvas_item;
render_mode blend_add;
// What the glass throws back, laid over whatever is behind it.
#include "res://assets/shaders/instrument_light.gdshaderinc"
varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	vec4 c = lit(TEXTURE, UV, 0.0);
	COLOR = vec4(pow(c.rgb * ink.g, vec3(1.0 / 2.2)), c.a * ink.a);
}
