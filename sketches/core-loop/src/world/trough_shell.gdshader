shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// UV.x is metres down the trough. The walls darken and catch moving light as the flood comes, and stay wet behind it.
uniform float front_m = -10000.0;
uniform float body_m = 150.0;

const float LIT_AHEAD_M = 80.0;

varying float ahead_m;
varying vec2 place;

void vertex() {
	ahead_m = UV.x - front_m;
	place = UV;
}

void fragment() {
	// Fronts face out. Only a wall between the camera and the ball fades, never the one being ridden.
	if (FRONT_FACING && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float coming = (1.0 - smoothstep(0.0, LIT_AHEAD_M, ahead_m)) * (1.0 - smoothstep(body_m, body_m + 60.0, -ahead_m));
	float wet = (1.0 - smoothstep(-4.0, 6.0, ahead_m)) * (1.0 - smoothstep(body_m, body_m + 200.0, -ahead_m));
	float ripple = sin(place.x * 0.55 + place.y * 5.0 - TIME * 1.7) + sin(place.x * 0.31 - place.y * 7.0 - TIME * 1.1) + sin(place.x * 0.83 + place.y * 2.0 - TIME * 2.3);
	float light = pow(clamp(ripple / 3.0 * 0.5 + 0.5, 0.0, 1.0), 4.0);
	ALBEDO = COLOR.rgb * mix(vec3(1.0), vec3(0.62, 0.74, 0.76), max(coming * 0.7, wet));
	EMISSION = vec3(0.50, 0.78, 0.74) * light * coming * 0.32;
	ROUGHNESS = mix(0.9, 0.35, wet);
}
