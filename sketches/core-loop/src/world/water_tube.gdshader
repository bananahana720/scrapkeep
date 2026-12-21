shader_type spatial;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// 1 inside the bore. The bore is never cut open: the lens is kept inside it, and a hole there
// would show the player rock instead of a tube.
uniform float wet = 0.0;
uniform vec3 stone : source_color = vec3(0.42, 0.43, 0.45);

void fragment() {
	if (wet < 0.5 && !IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float hoop = fract(UV.x / 6.0);
	float line = 1.0 - smoothstep(0.03, 0.05, min(hoop, 1.0 - hoop));
	ALBEDO = stone * (1.0 - 0.35 * line * wet);
	ROUGHNESS = mix(0.9, 0.45, wet);
	EMISSION = ALBEDO * 0.16 * wet;
}
