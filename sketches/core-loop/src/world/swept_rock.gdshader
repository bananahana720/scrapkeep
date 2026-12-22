shader_type spatial;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://src/world/tube_window.gdshaderinc"

uniform sampler2D stone_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(0.60, 0.53, 0.46);
uniform float tile_m = 15.0;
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
	vec3 share = pow(abs(facing), vec3(4.0));
	share /= share.x + share.y + share.z;
	vec3 p = world / tile_m;
	vec3 colour = texture(stone_colour, p.zy).rgb * share.x + texture(stone_colour, p.xz).rgb * share.y
			+ texture(stone_colour, p.xy).rgb * share.z;
	vec3 nx = texture(stone_normal, p.zy).xyz * 2.0 - 1.0;
	vec3 ny = texture(stone_normal, p.xz).xyz * 2.0 - 1.0;
	vec3 nz = texture(stone_normal, p.xy).xyz * 2.0 - 1.0;
	vec3 bump = vec3(0.0, nx.y, nx.x) * share.x + vec3(ny.x, 0.0, ny.y) * share.y + vec3(nz.xy, 0.0) * share.z;
	vec3 normal = normalize(facing + bump * 0.8);
	ALBEDO = colour * tint;
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
	if (inflow_m > 0.0) {
		// The threads all point at the throat, so the ground itself shows where to go.
		float across = (UV.y - 0.5) * 2.0;
		float out_m = inflow_m - UV.x + inflow_mouth.y;
		float ray = across * inflow_mouth.x * 1.5 / out_m * 14.0;
		float run = UV.x - TIME * 9.0 * water_flow_scale;
		float weave = eddy(vec2(run * 0.09, ray)) * 1.6;
		float fine = eddy(vec2(run * 0.55, ray * 6.5 + weave * 3.0));
		float thread = smoothstep(0.46, 0.82, eddy(vec2(run * 0.12, ray * 1.8 + weave))) * (0.4 + 0.8 * fine);
		float sheet = smoothstep(0.0, 0.55, UV.x / inflow_m - abs(across) * abs(across) * 0.9 + 0.12 * eddy(vec2(run * 0.2, ray)));
		ALBEDO = mix(ALBEDO, mix(vec3(0.02, 0.10, 0.12), vec3(0.62, 0.86, 0.86), thread * 0.8), sheet * 0.85);
		EMISSION = vec3(0.30, 0.62, 0.66) * thread * sheet * 0.5;
		ROUGHNESS = mix(ROUGHNESS, 0.16, sheet);
		normal = normalize(mix(normal, facing + vec3(thread * 0.12, 0.0, 0.0), sheet));
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(normal, 0.0)).xyz);
}
