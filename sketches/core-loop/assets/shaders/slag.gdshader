shader_type spatial;
render_mode cull_disabled, shadows_disabled;
#include "res://assets/shaders/world_patch.gdshaderinc"
// Melted slag: nearly white where it is hottest, light red, dull red, then a black crust. It cools from its edges and in cracked
// plates, and it runs. UV.x lies across it from -1 to 1, UV.y along it in metres.

uniform float heat : hint_range(0.0, 1.0) = 1.0;
// So far it has run, in metres, and how much of its width is still hot.
uniform float front = 100.0;
uniform float hot_half = 1.0;
uniform float flow = 1.0;

void fragment() {
	vec2 run = vec2(UV.x * 1.6, UV.y - TIME * 1.4 * flow);
	float rough = world_patch(run * 1.7) * 0.6 + world_patch(run * 4.3) * 0.4;
	float ragged = (rough - 0.5) * 0.9;
	if (UV.y > front + ragged || abs(UV.x) > 1.0 - 0.10 * rough) {
		discard;
	}
	float in_from_edge = hot_half - abs(UV.x);
	float tip = smoothstep(0.0, 1.2, front - UV.y);
	float hot = clamp(heat * 0.75 + rough * 0.45 - 0.2, 0.0, 1.0) * smoothstep(-0.06, 0.22, in_from_edge + ragged * 0.12);
	hot = mix(hot, max(hot, 0.85 * heat), 1.0 - tip);
	vec3 colour = vec3(0.045, 0.035, 0.035);
	colour = mix(colour, vec3(0.55, 0.05, 0.02), step(0.16, hot));
	colour = mix(colour, vec3(1.0, 0.24, 0.03), step(0.38, hot)); // danger: hot slag burns the ball that rolls on it
	colour = mix(colour, vec3(1.0, 0.38, 0.14), step(0.62, hot)); // danger: hot slag burns the ball that rolls on it
	colour = mix(colour, vec3(1.0, 0.92, 0.58), step(0.84, hot));
	ALBEDO = colour * (1.0 - step(0.16, hot));
	ROUGHNESS = 0.9;
	EMISSION = colour * step(0.16, hot) * 1.5;
}
