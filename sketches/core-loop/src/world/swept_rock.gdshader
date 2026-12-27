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
	float film = 0.0;
	if (inflow_m > 0.0) {
		// The threads all point at the throat, so the ground itself shows where to go.
		float across = (UV.y - 0.5) * 2.0;
		float out_m = inflow_m - UV.x + inflow_mouth.y;
		float ray = across * inflow_mouth.x * 1.5 / out_m * 14.0;
		float run = UV.x - TIME * 9.0 * water_flow_scale;
		// The runs keep to channels in the rock, so they wind and stay where they are while the water moves in them.
		float bed = ray + 2.2 * (eddy(vec2(UV.x * 0.16, ray * 0.45)) - 0.5) + 0.7 * (eddy(vec2(UV.x * 0.55, ray * 1.3)) - 0.5);
		float fine = eddy(vec2(run * 0.55, bed * 3.0));
		// Only a few runs carry enough water to break white, each a hand wide. The rest is a film that shines.
		float off = abs(eddy(vec2(UV.x * 0.07, bed * 0.8)) - 0.5) / 1.2;
		float pixel = fwidth(ray);
		float wide = max(0.05, pixel);
		thread = (1.0 - smoothstep(wide * 0.5, wide * 1.5, off)) * 0.05 / wide;
		thread *= smoothstep(0.42, 0.62, eddy(vec2(UV.x * 0.03 + 7.0, bed * 0.35 + 3.0)));
		thread *= smoothstep(0.20, 0.70, fine) * (0.35 + 0.9 * eddy(vec2(run * 1.6, bed * 7.0)));
		film = 0.35 + 0.65 * smoothstep(0.30, 0.62, eddy(vec2(run * 0.06, bed * 1.8)));
		sheet = smoothstep(0.0, 0.55, UV.x / inflow_m - abs(across) * abs(across) * 0.9 + 0.12 * eddy(vec2(run * 0.2, ray)));
	}
	Surface rock = world_rock(world, face, 0.4, sheet);
	// Water a finger deep on dark basalt: the rock keeps its own grain and colour, darker for being soaked.
	vec3 normal = normalize(mix(rock.normal, face + vec3(thread * 0.12, 0.0, 0.0), sheet * film * 0.45));
	float grey = dot(rock.albedo, vec3(0.2126, 0.7152, 0.0722));
	vec3 soaked = mix(rock.albedo, vec3(1.10, 1.0, 0.90) * grey, 0.65) * 0.50;
	vec3 water = mix(soaked, vec3(0.60, 0.58, 0.53), thread * 0.75);
	ALBEDO = mix(rock.albedo, water, sheet);
	EMISSION = vec3(0.48, 0.46, 0.41) * thread * sheet * 0.14;
	ROUGHNESS = mix(rock.roughness, mix(0.42, 0.15, film), sheet);
	AO = rock.occlusion;
	AO_LIGHT_AFFECT = 0.43;
	SPECULAR = 0.32;
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
