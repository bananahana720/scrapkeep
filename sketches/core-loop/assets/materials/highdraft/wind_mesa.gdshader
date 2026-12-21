shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D strata : repeat_enable, filter_linear_mipmap;
uniform float mist_level;
uniform vec3 skylight : source_color;
uniform vec3 sunlight : source_color;

varying vec2 face;
varying vec3 pigment;
varying vec3 ambient;
varying float stone;

void vertex() {
	// The exposed crown catches the sun. The keel picks up light from the cloud sea.
	face = vec2(VERTEX.x + VERTEX.z * 0.76, VERTEX.y);
	stone = smoothstep(0.0, 0.09, COLOR.r - COLOR.g);
	vec3 normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float foot = 1.0 - smoothstep(-4.0, 70.0, VERTEX.y);
	float direct = smoothstep(-0.26, 0.85, dot(normal, vec3(-0.81, 0.46, -0.36)));
	vec3 fill = skylight * (1.12 + 0.72 * normal.y);
	vec3 sun = sunlight * vec3(1.74, 1.45, 1.18) * direct;
	float distance_m = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float near_face = (1.0 - smoothstep(60.0, 460.0, distance_m)) * (1.0 - direct);
	float haze = 0.018 + 0.86 * smoothstep(360.0, 1570.0, distance_m);
	float altitude = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	haze = max(haze, 0.42 * (1.0 - smoothstep(mist_level - 8.0, mist_level + 24.0, altitude)) * foot);
	vec3 tint = mix(vec3(1.0), vec3(0.43, 0.46, 0.62), near_face) * (1.0 - haze);
	pigment = COLOR.rgb * (fill + sun) * tint;
	ambient = skylight * (0.02 + foot * 0.17) * tint + mix(skylight, sunlight, 0.19) * haze;
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	// A continuous bed across each tower, with stone grain running down its flutes.
	vec3 grain = texture(strata, face * vec2(0.012, 0.017)).rgb;
	float flutes = texture(strata, face * vec2(-0.071, 0.006)).g;
	vec3 fracture = (0.12 + 1.6 * grain.ggg + 0.42 * grain.rgb) * (0.67 + 1.1 * flutes);
	ALBEDO = pigment * mix(vec3(1.15), fracture, stone) + ambient;
}
