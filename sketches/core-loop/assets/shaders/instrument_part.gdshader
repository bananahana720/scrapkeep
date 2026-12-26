shader_type canvas_item;
// One lit part. The colour it is drawn with means: red how bright its lamp burns, green how dark it is dimmed.
#include "res://assets/shaders/instrument_light.gdshaderinc"
varying vec4 ink;

void vertex() {
	ink = COLOR;
}

void fragment() {
	vec4 c = lit_by(texture(TEXTURE, UV), texture(TEXTURE, UV + vec2(0.5, 0.0)).rgb, texture(TEXTURE, UV + vec2(0.0, 0.5)).rgb,
		texture(TEXTURE, UV + vec2(0.5, 0.5)).rgb, ink.r);
	COLOR = vec4(to_screen(c.rgb * ink.g), c.a * ink.a);
}
