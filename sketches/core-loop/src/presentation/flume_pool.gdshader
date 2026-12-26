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
// How much of the red edge is lit. It stands on the water's front and stops at the high-water line.
uniform float danger;
uniform vec3 danger_color : source_color;
// How far out the bank comes up through the water first.
uniform float brink;
// Where it ends in the outlet, along X.
uniform float sill;
varying vec2 bed;
varying float run;

void vertex() {
	bed = VERTEX.xz;
	float r = length(bed);
	vec2 churn = textureLod(erosion, bed * 0.12 + vec2(clock * 0.5, clock * -0.3), 0.0).rg;
	float tear = sin(bed.x * 0.95 + sin(bed.y + clock * 6.0)) + 2.4 * (churn.x - 0.5);
	// It wells up at the pump and runs out to the bank, so the way from it is the way to dry ground.
	run = mix(-4.0, radius + 2.0, fill) - r + tear;
	if (advancing) {
		// A torn face runs out to the wall. It levels out before contact starts.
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
	vec3 silt = mix(vec3(0.045, 0.033, 0.027), vec3(0.17, 0.126, 0.105), 0.5 + 0.45 * eddy);
	vec3 pool = mix(silt, vec3(0.56, 0.47, 0.38), foam);
	float cover = 1.0 - smoothstep(radius - 0.95, radius, max(r, bed.x + radius - sill) + 0.54 * curl.x);
	float water = advancing ? smoothstep(0.0, 0.25, run) : fill;
	float stain = smoothstep(0.0, 0.9, wet + 0.27 * curl.x) * wet;
	// Teeth that point the way the water goes.
	float front = min(mix(-4.0, radius + 2.0, fill), brink - 1.6);
	float tooth = 1.0 - abs(fract(atan(bed.y, bed.x) / TAU * 72.0) - 0.5) * 2.0;
	float ahead = max(r, bed.x + brink - sill) - front;
	float soft = fwidth(r) + 0.04;
	float edge = danger * smoothstep(-soft, 0.0, ahead + mix(0.45, 1.8, fill)) * (1.0 - smoothstep(0.3 + 1.2 * tooth - soft, 0.3 + 1.2 * tooth, ahead));
	ALBEDO = mix(mix(vec3(0.016, 0.012, 0.01), pool, water), danger_color, edge);
	ALPHA = max(mix(stain * 0.62, 0.78 + 0.17 * foam, water) * cover, edge) * chase_coverage(VERTEX, VIEW_MATRIX);
}
