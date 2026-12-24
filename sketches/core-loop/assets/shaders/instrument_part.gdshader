shader_type canvas_item;
// One lit part. The colour it is drawn with means: red how bright its lamp burns, green how dark it is dimmed.
#include "res://assets/shaders/instrument_light.gdshaderinc"
varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	vec4 c = lit(TEXTURE, UV, ink.r);
	COLOR = vec4(to_screen(c.rgb * ink.g), c.a * ink.a);
}
