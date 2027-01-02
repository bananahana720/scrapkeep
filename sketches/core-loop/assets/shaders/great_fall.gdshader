shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
// A thin fall of water, from the lip of its trough to the rock. UV.x runs across it and UV.y down it in metres.

#include "res://assets/shaders/world_patch.gdshaderinc"

const vec3 WATER = vec3(0.330, 0.400, 0.470);
const vec3 WHITE = vec3(0.640, 0.700, 0.760);

uniform float motion = 1.0;

void fragment() {
	// It falls faster the farther it has come, so its streaks grow longer.
	float down = sqrt(UV.y + 0.5) * 3.2 - TIME * 4.0 * motion;
	float body = 0.6 * world_patch(vec2(UV.x * 7.0, down)) + 0.4 * world_patch(vec2(UV.x * 17.0 + 5.0, down * 1.7));
	float side = 1.0 - smoothstep(0.55, 1.0, abs(UV.x) + 0.5 * (body - 0.5));
	ALBEDO = mix(WATER, WHITE, smoothstep(0.4, 0.75, body));
	ALPHA = side * (0.35 + 0.6 * smoothstep(0.25, 0.7, body));
	ROUGHNESS = 0.3;
}
