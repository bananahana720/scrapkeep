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
// How far the water boils: from nothing, before it burns, to all of it while it does.
uniform float hot;
uniform vec3 danger_color : source_color;
// Where it ends in the outlet, along X, and from where to where the outlet is open, along Z.
uniform float sill;
uniform vec2 mouth;
// How far apart the bubbles stand, in metres.
const float BUBBLES = 2.4;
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
	// Nothing holds the water back in the outlet, so there it runs out thin over the level floor.
	float beach = 1.0 - smoothstep(1.4, 8.0, sill - bed.x);
	beach *= smoothstep(mouth.x, mouth.x + 1.5, bed.y) * (1.0 - smoothstep(mouth.y - 1.5, mouth.y, bed.y));
	VERTEX.y = mix(VERTEX.y, min(VERTEX.y, 0.045), beach);
}

vec2 scatter(vec2 cell) {
	return fract(sin(vec2(dot(cell, vec2(127.1, 311.7)), dot(cell, vec2(269.5, 183.3)))) * 43758.5453);
}

// Rings that swell and burst (x), and the hot seams between them (y).
vec2 boiling(vec2 at) {
	vec2 cell = floor(at);
	float nearest = 9.0;
	float second = 9.0;
	float rings = 0.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 other = cell + vec2(float(x), float(y));
			vec2 own = scatter(other);
			float d = distance(at, other + 0.2 + 0.6 * own);
			float age = fract(clock * 0.8 + own.x * 7.0);
			rings = max(rings, (1.0 - smoothstep(0.03, 0.09, abs(d - 0.08 - 0.34 * age))) * (1.0 - age * age) * step(0.35, own.y));
			second = min(second, max(nearest, d));
			nearest = min(nearest, d);
		}
	}
	return vec2(rings, 1.0 - smoothstep(0.05, 0.15, second - nearest));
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
	float thick = 0.78 + 0.17 * foam;
	if (hot > 0.0) {
		vec2 boil = boiling(bed / BUBBLES + 0.3 * curl.xy + 0.1 * vec2(roll, churn));
		vec3 deep = vec3(0.2, 0.02, 0.012) * (1.0 + 0.9 * eddy) + 0.25 * danger_color * foam;
		pool = mix(pool, mix(deep, danger_color, boil.y), hot);
		pool = mix(pool, vec3(0.93, 0.82, 0.74), boil.x * hot);
		thick = mix(thick, 1.0, hot);
	}
	ALBEDO = mix(vec3(0.016, 0.012, 0.01), pool, water);
	ALPHA = mix(stain * 0.62, thick, water) * cover * chase_coverage(VERTEX, VIEW_MATRIX);
}
