shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://assets/shaders/world_water.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform sampler2D erosion : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float top;
uniform bool vapour;
uniform float strength;
varying vec2 bed;
varying float crest;

void vertex() {
	// The cross-section has a steep toe and a long, shallow back.
	// Tear the lip along the direction of travel, never above the contact plane.
	float x = VERTEX.x;
	float back = 3.0 - VERTEX.z;
	float eddy = sin(x * 1.8 + clock * 4.0) + 0.44 * sin(x * 4.2 - clock * 6.0);
	float torn = 0.48 * sin(x * 0.82 + eddy * 0.54 - clock * 2.6) + 0.22 * eddy;
	float rise = smoothstep(0.0, 0.62, back);
	crest = rise * (1.0 - smoothstep(0.72, 5.85, back));
	float roll = sin(back * 5.0 + clock * 12.0 + eddy);
	VERTEX.z = -back + torn + 0.15 * roll * crest;
	VERTEX.y = top * crest * (1.0 - 0.1 * (1.0 - roll) * smoothstep(0.8, 1.8, back));
	if (vapour) {
		float h = back / 6.0;
		VERTEX.y = top * 0.81 + h * (1.8 + eddy * 0.45);
		VERTEX.z = torn - 0.6 - h * (1.4 + 0.4 * roll);
	}
	bed = vec2(back, x);
}

void fragment() {
	vec3 curl = water_current(erosion, bed, -clock * 3.3);
	float side = 1.0 - smoothstep(12.0, 16.0, abs(bed.y) + curl.x);
	float foam = smoothstep(0.46, 0.93, crest + (curl.z - 0.55) * 1.65 - 0.1 * bed.x);
	vec3 silt = mix(vec3(0.032, 0.078, 0.057), vec3(0.19, 0.27, 0.21), curl.z);
	vec3 froth = vec3(0.72, 0.80, 0.69) * (0.78 + 0.35 * curl.y);
	float opacity = smoothstep(0.01, 0.27, crest);
	if (vapour) {
		float h = bed.x / 6.0;
		opacity = 0.48 * smoothstep(0.33, 0.74, curl.z - 0.25 * h) * (1.0 - smoothstep(0.08, 1.0, h));
		foam = 1.0;
	}
	ALBEDO = mix(silt, froth, foam);
	ALPHA = strength * side * opacity * chase_coverage(VERTEX, VIEW_MATRIX);
}
