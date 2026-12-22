shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://assets/shaders/world_water.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform sampler2D erosion : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float wet;
uniform float fill;
uniform float radius;
varying vec2 bed;

void vertex() {
	bed = VERTEX.xz;
}

void fragment() {
	float r = length(bed);
	vec3 curl = water_current(erosion, bed, clock * 2.6);
	float edge = r - radius * (1.0 - fill) + 1.3 * curl.y;
	float rim = 1.0 - smoothstep(0.0, 1.4, abs(edge));
	float foam = smoothstep(0.61, 0.87, curl.z + rim * 0.34);
	vec3 pool = mix(vec3(0.058, 0.129, 0.099), vec3(0.54, 0.63, 0.55), foam);
	float cover = 1.0 - smoothstep(radius - 0.1, radius, r);
	float water = smoothstep(-0.9, 0.0, edge) * smoothstep(0.0, 0.08, fill);
	float stain = smoothstep(0.0, 0.9, wet + 0.27 * curl.x) * wet;
	ALBEDO = mix(vec3(0.012, 0.023, 0.019), pool, water);
	ALPHA = mix(stain * 0.54, 0.69 + 0.22 * foam, water) * cover * chase_coverage(VERTEX, VIEW_MATRIX);
}
