shader_type spatial;
render_mode cull_disabled, depth_draw_never;

// The floor a burst leaves wet, see water_burst.gdshader. UV.x runs once round it, UV.y is 0 in the middle and 1 at the rim.
#define WATER_PLAIN
#include "res://assets/shaders/water_body.gdshaderinc"
#include "res://src/world/water_burst_ground.gdshaderinc"

uniform float age = 0.0;
uniform float radius_m = 5.0;
uniform float luck = 0.0;
uniform float dries_s = 6.0;

const vec3 DAMP = vec3(0.050, 0.027, 0.015);

void vertex() {
	float turn = UV.x * TAU;
	VERTEX = vec3(cos(turn) * radius_m * UV.y, 0.10 + ground_at(UV.x, UV.y), sin(turn) * radius_m * UV.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float blot = textureLod(water_foam, vec2(cos(UV.x * TAU), sin(UV.x * TAU)) * UV.y * 0.45 + luck, 4.0).r;
	float wet = smoothstep(0.04, 0.25, age) * (1.0 - smoothstep(dries_s * 0.35, dries_s, age + blot * dries_s * 0.4));
	// Puddles stand in the middle and shine, the damp earth round them is only darker.
	float pool = smoothstep(0.35, 0.6, blot + 0.45 * (1.0 - UV.y)) * smoothstep(0.5, 1.0, wet);
	ALBEDO = DAMP * mix(1.0, 0.75, pool);
	ROUGHNESS = mix(0.60, 0.30, pool);
	SPECULAR = mix(0.12, 0.22, pool);
	ALPHA = mix(0.62, 0.78, pool) * wet * smoothstep(0.0, 0.07, 1.0 - UV.y - 0.35 * blot) * water_near(VERTEX);
}
