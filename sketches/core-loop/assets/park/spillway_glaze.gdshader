shader_type spatial;

// The fast water of World 1: a thin sheet running down a worn concrete side channel between two steel lips.
// It speeds up a rider, so its way must read at speed: long threads and bowed roll waves run with the
// current, and worn arrows on the bed point along it. The flow runs with the strip's own direction.

#include "res://assets/shaders/world_concrete.gdshaderinc"

global uniform float water_flow_scale;
uniform sampler2D waves : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
instance uniform vec4 channel; // centre xz, direction xz
instance uniform vec3 extent; // half length, inner edge, outer edge

const float LIP_M = 0.24;
const float FLOW_MPS = 11.0;
const float ROLL_MPS = 7.0;
const float ROLL_M = 9.0;
const float ARROW_M = 16.0;

varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec2 rel = world.xz - channel.xy;
	vec2 side = vec2(channel.w, -channel.z);
	float across = dot(rel, side);
	float along = dot(rel, channel.zw);
	float width = extent.z - extent.y;
	float a = abs(across) - extent.y;
	float edge = min(min(a, width - a), extent.x - abs(along));
	if (edge < 0.0) {
		discard;
	}
	float time = TIME * water_flow_scale;
	vec3 n = normalize(world_normal);
	Pour bed = world_concrete(world, n);

	// The sheet: threads drawn long by the current over slower eddies.
	vec2 drift = vec2(a, along - time * FLOW_MPS);
	float eddy = world_patch(drift * vec2(0.55, 0.09));
	vec2 pulled = drift + vec2(0.7 * eddy, 0.0);
	float thread = 0.6 * world_patch(pulled * vec2(4.2, 0.17) + 3.7) + 0.4 * world_patch(pulled * vec2(11.0, 0.42) + 9.1);
	vec2 ripple = texture(waves, (drift + eddy) * vec2(0.42, 0.13)).xy * 2.0 - 1.0;
	// Roll waves: steep in front, long behind, their middle ahead of the drag of both lips.
	float middle = (a / width - 0.5) * 2.0;
	float phase = (along - time * ROLL_MPS) / ROLL_M + 0.17 * middle * middle + 0.30 * (eddy - 0.5);
	float crest = fract(phase);
	float front = smoothstep(0.80, 0.97, crest) * (1.0 - smoothstep(0.96, 1.0, crest));
	float wall = 1.0 - smoothstep(0.0, 0.55 + 0.5 * eddy, edge - LIP_M);
	float foam = front * smoothstep(0.40, 0.66, thread);
	foam = max(foam, 0.42 * smoothstep(0.60, 0.80, thread));
	foam = max(foam, 0.6 * wall * smoothstep(0.35, 0.6, thread));

	// Under it: wet concrete, stained by weed and iron where the sheet runs thin.
	vec3 wet = bed.albedo * vec3(0.60, 0.60, 0.54);
	wet = mix(wet, vec3(0.055, 0.062, 0.034), smoothstep(0.52, 0.8, world_patch(vec2(across * 0.8, along * 0.07))) * 0.7);
	// Painted arrows, a third of them worn off, bent a little by the water over them.
	vec2 at = vec2(middle + ripple.x * 0.05, along + ripple.y * 0.12);
	float arrow = (fract(at.y / ARROW_M) - 0.5) * ARROW_M + 4.6 * abs(at.x);
	float paint = (1.0 - smoothstep(1.30, 1.42, abs(arrow))) * (1.0 - smoothstep(0.70, 0.74, abs(at.x)));
	paint *= smoothstep(0.34, 0.46, world_patch(vec2(across * 4.5, along * 1.6)) * 0.6 + 0.4 * world_patch(world.xz * 7.0));

	vec3 water = mix(wet, vec3(0.045, 0.105, 0.098), 0.28 + 0.30 * eddy);
	water = mix(water, vec3(0.60, 0.47, 0.22), paint * 0.8);
	vec3 sheet = mix(water, vec3(0.58, 0.62, 0.58), clamp(foam, 0.0, 1.0) * 0.75);
	vec3 slope = n + vec3(side.x, 0.0, side.y) * ripple.x * 0.30 + vec3(channel.z, 0.0, channel.w) * (ripple.y * 0.22 + front * 0.35);

	// The steel lip each side: plate iron with a bright worn edge, bolted down, joined every six metres.
	float lip = 1.0 - smoothstep(LIP_M, LIP_M + bed.pixel, min(a, width - a));
	float sharp = 1.0 - smoothstep(0.03, 0.12, bed.pixel);
	vec2 bolt = vec2(min(a, width - a) - 0.5 * LIP_M, (fract(along / 0.75) - 0.5) * 0.75);
	float head = (1.0 - smoothstep(0.035, 0.045, length(bolt))) * sharp;
	float joint = step(abs(fract(along / 6.0) - 0.5) * 6.0, 0.02) * sharp;
	float rust = smoothstep(0.35, 0.7, world_patch(vec2(across * 2.0, along * 0.8)));
	vec3 iron = mix(vec3(0.105, 0.098, 0.090), vec3(0.17, 0.066, 0.028), rust);
	iron = mix(iron, vec3(0.34, 0.31, 0.27), smoothstep(LIP_M - 0.07, LIP_M - 0.02, min(a, width - a)) * 0.8);
	iron = mix(iron * (1.0 - 0.7 * joint), vec3(0.26, 0.21, 0.16), head);

	ALBEDO = mix(sheet, iron, lip);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(slope, n, lip)), 0.0)).xyz);
	ROUGHNESS = mix(mix(0.24, 0.62, clamp(foam, 0.0, 1.0)), mix(0.45, 0.8, rust), lip);
	METALLIC = lip * 0.5 * (1.0 - rust);
	SPECULAR = 0.36;
	// The canal lies in shade; moving white must still carry.
	EMISSION = mix(vec3(0.06, 0.072, 0.068) * foam, vec3(0.0), lip);
}
