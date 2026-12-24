shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The gauge as a plate on the ball.
#include "res://assets/shaders/instrument_gauge.gdshaderinc"

void fragment() {
	vec4 c = gauge(vec2(UV.x - 0.5, 0.5 - UV.y) * 2.64);
	ALBEDO = to_light(c.rgb);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
