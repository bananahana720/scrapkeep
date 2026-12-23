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
		VERTEX.y -= (top - 0.045) * (1.0 - mix(depth, 1.0, smoothstep(0.92, 1.0, fill)));
	}
}

void fragment() {
	float r = length(bed);
	vec3 curl = water_current(erosion, bed, clock * 2.6);
	float rim = 1.0 - smoothstep(0.55, 2.25, abs(run - 0.74 + curl.x));
	// Break the foam into drifting eddies. A periodic radial wave here
	// reads as concentric target markings from the top of the bank.
	vec2 drift = bed * 0.54 + vec2(clock * 1.6, -clock * 0.73);
	float roll = sin(drift.x + 2.5 * sin(drift.y + curl.x * 3.0));
	float churn = sin(dot(drift, vec2(1.62, 2.32)) + 3.4 * roll + 4.2 * curl.y);
	float eddy = 0.35 * roll + 0.24 * churn + 0.41 * sin(drift.y * 1.7 + churn + curl.x * 5.0);
	float foam = smoothstep(0.61, 0.96, eddy + (curl.z - 0.75) * 1.75 + rim * 1.18);
	vec3 silt = mix(vec3(0.045, 0.021, 0.009), vec3(0.17, 0.078, 0.034), 0.5 + 0.45 * eddy);
	vec3 pool = mix(silt, vec3(0.56, 0.44, 0.31), foam);
	float cover = 1.0 - smoothstep(radius - 0.95, radius, r + 0.54 * curl.x);
	float water = advancing ? smoothstep(0.0, 0.25, run) : fill;
	float stain = smoothstep(0.0, 0.9, wet + 0.27 * curl.x) * wet;
	ALBEDO = mix(vec3(0.016, 0.011, 0.007), pool, water);
	ALPHA = mix(stain * 0.62, 0.78 + 0.17 * foam, water) * cover * chase_coverage(VERTEX, VIEW_MATRIX);
}
