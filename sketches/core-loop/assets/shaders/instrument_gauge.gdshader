shader_type canvas_item;
#include "res://assets/shaders/instrument_gauge.gdshaderinc"

void fragment() {
	COLOR = gauge(vec2(UV.x - 0.5, 0.5 - UV.y) * 2.64);
}
