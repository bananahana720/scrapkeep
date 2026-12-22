shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://assets/shaders/world_water.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform sampler2D erosion : repeat_enable, filter_linear_mipmap;
uniform float clock;
uniform float wet;
uniform float fill;
uniform float radius;
uniform float top;
uniform bool advancing;
varying vec2 bed;
varying float run;

void vertex() {
	bed = VERTEX.xz;
	float r = length(bed);
	vec2 churn = textureLod(erosion, bed * 0.12 + vec2(clock * 0.5, clock * -0.3), 0.0).rg;
	float tear = sin(bed.x * 0.95 + sin(bed.y + clock * 6.0)) + 2.4 * (churn.x - 0.5);
	run = r - mix(radius + 2.0, -4.0, fill) + tear;
	if (advancing) {
		// A torn face sweeps in from the wall. It levels out before contact starts.
		float lip = smoothstep(0.0, 0.65, run) * (1.0 - smoothstep(0.9, 4.3, run));
		float depth = max(lip, smoothstep(0.0, 5.0, run) * fill);
		VERTEX.y -= top * (1.0 - mix(depth, 1.0, smoothstep(0.92, 1.0, fill)));
	}
}

void fragment() {
	float r = length(bed);
	vec3 curl = water_current(erosion, bed, clock * 2.6);
	float rim = 1.0 - smoothstep(0.55, 2.25, abs(run - 0.74 + curl.x));
	float churn = sin(r * 3.7 + clock * 11.0 + 5.6 * curl.y);
	float foam = smoothstep(0.73, 0.94, curl.z + 0.15 * churn + rim * 0.48);
	vec3 silt = mix(vec3(0.009, 0.024, 0.017), vec3(0.039, 0.097, 0.069), curl.z);
	vec3 pool = mix(silt, vec3(0.49, 0.57, 0.47), foam);
	float cover = 1.0 - smoothstep(radius - 0.95, radius, r + 0.54 * curl.x);
	float water = advancing ? smoothstep(0.0, 0.25, run) : fill;
	float stain = smoothstep(0.0, 0.9, wet + 0.27 * curl.x) * wet;
	ALBEDO = mix(vec3(0.009, 0.016, 0.014), pool, water);
	ALPHA = mix(stain * 0.62, 0.78 + 0.17 * foam, water) * cover * chase_coverage(VERTEX, VIEW_MATRIX);
}
