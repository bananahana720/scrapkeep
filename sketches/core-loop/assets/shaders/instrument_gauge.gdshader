shader_type canvas_item;
#include "res://assets/shaders/instrument_gauge.gdshaderinc"

void fragment() {
	// What came in is how far the display has faded: the dial goes with the tools beside it.
	float there = COLOR.a;
	COLOR = gauge(vec2(UV.x - 0.5, 0.5 - UV.y) * 2.64);
	COLOR.a *= there;
}
