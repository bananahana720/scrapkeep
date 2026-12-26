shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://assets/shaders/world_water.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform sampler2D erosion : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float top;
uniform bool vapour;
uniform float strength;
// The wave burns with the water it runs over: 0 mud, 1 as red as the pool.
uniform float hot;
uniform vec3 danger_color : source_color;
varying vec2 bed;
varying float crest;

void vertex() {
	// The cross-section has a steep toe and a long, shallow back.
	// Tear the lip along the direction of travel, never above the contact plane.
	float x = VERTEX.x;
	float back = 3.0 - VERTEX.z;
	float eddy = sin(x * 1.8 + clock * 4.0) + 0.44 * sin(x * 4.2 - clock * 6.0);
	float torn = 0.69 * sin(x * 0.82 + eddy * 0.54 - clock * 2.6) + 0.31 * eddy;
	float rise = smoothstep(0.0, 0.62, back);
	crest = rise * (1.0 - smoothstep(0.72, 5.85, back));
	float roll = sin(back * 5.0 + clock * 12.0 + eddy);
	VERTEX.z = -back + torn + 0.15 * roll * crest;
	VERTEX.y = top * crest * (1.0 - 0.1 * (1.0 - roll) * smoothstep(0.8, 1.8, back));
	if (vapour) {
		float h = back / 6.0;
		VERTEX.y = top * 0.81 + h * (1.45 + eddy * 0.27);
		VERTEX.z = torn - 0.6 - h * (1.4 + 0.4 * roll);
	}
	bed = vec2(back, x);
}

void fragment() {
	vec3 curl = water_current(erosion, bed, -clock * 3.3);
	float side = 1.0 - smoothstep(12.0, 16.0, abs(bed.y) + curl.x);
	float foam = smoothstep(0.34, 0.85, crest + (curl.z - 0.75) * 1.65 - 0.14 * bed.x);
	vec3 silt = mix(vec3(0.045, 0.033, 0.027), vec3(0.17, 0.126, 0.105), curl.z);
	// The steam over the wave stays white, the wave itself carries the canyon's mud.
	vec3 froth = (vapour ? vec3(0.56, 0.66, 0.57) : vec3(0.56, 0.47, 0.38)) * (0.78 + 0.35 * curl.y);
	float opacity = smoothstep(0.01, 0.27, crest);
	silt = mix(silt, vec3(0.2, 0.02, 0.012), hot);
	froth = mix(froth, danger_color, hot);
	if (vapour) {
		float h = bed.x / 6.0;
		opacity = 0.34 * smoothstep(0.49, 0.94, curl.z - 0.36 * h + 0.14 * sin(bed.y * 2.1 + 4.0 * h + clock * 5.0)) * (1.0 - smoothstep(0.08, 1.0, h));
		opacity *= 1.0 - 0.6 * hot;
		foam = 1.0;
	}
	ALBEDO = mix(silt, froth, foam);
	ALPHA = strength * side * opacity * chase_coverage(VERTEX, VIEW_MATRIX);
}
