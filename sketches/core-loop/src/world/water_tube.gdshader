shader_type spatial;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Keep ordinary bores closed. A return bend can fold between the lens and the ball.
uniform bool cut_bore = false;
uniform float wet = 0.0;
uniform vec3 stone : source_color = vec3(0.42, 0.43, 0.45);

void fragment() {
	if ((wet < 0.5 || cut_bore) && !IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float hoop = fract(UV.x / 6.0);
	float line = 1.0 - smoothstep(0.03, 0.05, min(hoop, 1.0 - hoop));
	ALBEDO = stone * (1.0 - 0.35 * line * wet);
	ROUGHNESS = mix(0.9, 0.45, wet);
	EMISSION = ALBEDO * 0.16 * wet;
}
