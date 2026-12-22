shader_type spatial;

#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://src/world/tube_window.gdshaderinc"

// Metres of shaped ground in front of a tube's mouth, with water running in over it. 0 for plain rock.
uniform float inflow_m = 0.0;
uniform vec2 inflow_mouth = vec2(20.0, 33.5);
global uniform float water_flow_scale;

varying vec3 world;
varying vec3 facing;

float grain(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float eddy(vec2 p) {
	vec2 base = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(base), grain(base + vec2(1.0, 0.0)), f.x),
			mix(grain(base + vec2(0.0, 1.0)), grain(base + vec2(1.0)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec2 at;
	if (window_edge(world, at) < 1.0) {
		discard;
	}
	vec3 face = normalize(facing);
	float sheet = 0.0;
	float thread = 0.0;
	if (inflow_m > 0.0) {
		// The threads all point at the throat, so the ground itself shows where to go.
		float across = (UV.y - 0.5) * 2.0;
		float out_m = inflow_m - UV.x + inflow_mouth.y;
		float ray = across * inflow_mouth.x * 1.5 / out_m * 14.0;
		float run = UV.x - TIME * 9.0 * water_flow_scale;
		float weave = eddy(vec2(run * 0.09, ray)) * 1.6;
		float fine = eddy(vec2(run * 0.55, ray * 6.5 + weave * 3.0));
		thread = smoothstep(0.62, 0.90, eddy(vec2(run * 0.10, ray * 9.0 + weave))) * smoothstep(0.25, 0.75, fine) * (0.35 + 0.9 * eddy(vec2(run * 2.1, ray * 23.0)));
		sheet = smoothstep(0.0, 0.55, UV.x / inflow_m - abs(across) * abs(across) * 0.9 + 0.12 * eddy(vec2(run * 0.2, ray)));
	}
	Surface rock = world_rock(world, face, 0.4, sheet);
	// A sheet a hand deep: the wet rock shows through it.
	vec3 normal = normalize(mix(rock.normal, face + vec3(thread * 0.12, 0.0, 0.0), sheet * 0.6));
	vec3 water = mix(rock.albedo * vec3(0.45, 0.75, 0.80) + vec3(0.004, 0.016, 0.020), vec3(0.55, 0.72, 0.72), thread * 0.7);
	ALBEDO = mix(rock.albedo, water, sheet);
	EMISSION = vec3(0.30, 0.50, 0.53) * thread * sheet * 0.22;
	ROUGHNESS = mix(rock.roughness, 0.16, sheet);
	AO = rock.occlusion;
	AO_LIGHT_AFFECT = 0.43;
	SPECULAR = 0.32;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
