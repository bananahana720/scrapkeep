shader_type spatial;
stencil_mode write, compare_always, 128;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform float charge = 0.0;
uniform vec4 ancient_light : source_color;
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}
void fragment() {
	if (VERTEX.z > horde_ball_view.z && horde_coverage(VERTEX, horde_ball_view) < 0.25) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.72;
	float blue = step(COLOR.r * 1.8, COLOR.b) * step(COLOR.g * 1.4, COLOR.b);
	EMISSION = ancient_light.rgb * blue * (0.35 + 1.65 * charge);
}
