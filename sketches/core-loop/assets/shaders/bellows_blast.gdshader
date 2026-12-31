shader_type spatial;
render_mode cull_disabled, shadows_disabled, unshaded;
#include "res://assets/shaders/world_patch.gdshaderinc"
// Fire that a bellows drives out before it. UV.x lies across the fan from -1 to 1, UV.y along it in metres. It is cut
// into flat tongues that run outward, brightest at the fire basket.

// Between these two distances there is fire.
uniform float front = 0.0;
uniform float tail = 0.0;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
// 1: the ball drove it out, and it cannot hurt it.
uniform float mine : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 run = vec2(UV.x * (1.0 + UV.y * 0.28), UV.y * 0.55 - TIME * 9.0);
	float tongues = world_patch(run * 1.1) * 0.6 + world_patch(run * 2.7) * 0.4;
	float side = 1.0 - abs(UV.x);
	float ends = min(smoothstep(-0.4, 3.2, front - UV.y + (tongues - 0.5) * 3.0), smoothstep(-0.6, 1.2, UV.y - tail));
	float hot = (tongues * 1.05 + 0.18 * strength) * smoothstep(0.0, 0.35, side) * ends;
	if (hot < 0.30) {
		discard;
	}
	vec3 burns = vec3(0.62, 0.06, 0.02); // danger: the bellows' fire burns the ball in its fan
	burns = mix(burns, vec3(1.0, 0.24, 0.03), step(0.40, hot)); // danger: the bellows' fire burns the ball in its fan
	burns = mix(burns, vec3(1.0, 0.38, 0.14), step(0.55, hot)); // danger: the bellows' fire burns the ball in its fan
	burns = mix(burns, vec3(1.7, 1.45, 1.1), step(0.70, hot));
	vec3 sent = mix(vec3(0.02, 0.30, 0.32), vec3(0.10, 0.72, 0.70), step(0.45, hot));
	sent = mix(sent, vec3(1.3, 1.6, 1.5), step(0.70, hot));
	ALBEDO = mix(burns, sent, step(0.5, mine));
}
