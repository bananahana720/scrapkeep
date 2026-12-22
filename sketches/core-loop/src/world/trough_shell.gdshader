shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// UV.x is metres down the trough. The walls darken and catch moving light as the flood comes, and stay wet behind it.
uniform float front_m = -10000.0;
uniform float body_m = 150.0;
// The staves run down the trough, and iron hoops hold them. UV2.x is metres up the wall.
uniform sampler2D staves : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D staves_wet : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_m = 3.5;

const float LIT_AHEAD_M = 80.0;
// One board is this many times longer than wide on the sheet it is painted on, so speed draws it out.
const float LONG = 3.0;
const float HOOP_EVERY_M = 6.0;
const float HOOP_HALF_M = 0.22;
const vec3 IRON = vec3(0.16, 0.13, 0.115);

varying float ahead_m;
varying vec2 place;
varying vec2 board;

void vertex() {
	ahead_m = UV.x - front_m;
	place = UV;
	board = vec2(UV2.x, UV.x / LONG) / tile_m;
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
	float damp = max(coming * 0.7, wet);
	vec3 dry = texture(staves, board).rgb;
	dry = mix(vec3(dot(dry, vec3(0.3, 0.55, 0.15))), dry, 0.6);
	vec3 wood = COLOR.rgb * mix(dry * 1.7, texture(staves_wet, board).rgb * 2.6, damp * 0.8);
	float hoop = 1.0 - smoothstep(HOOP_HALF_M, HOOP_HALF_M + max(fwidth(place.x), 0.03), abs(mod(place.x, HOOP_EVERY_M) - HOOP_EVERY_M * 0.5));
	ALBEDO = mix(wood, IRON * (1.0 - damp * 0.3), hoop);
	EMISSION = vec3(0.50, 0.78, 0.74) * light * coming * 0.32;
	ROUGHNESS = mix(0.9, 0.5, wet);
}
