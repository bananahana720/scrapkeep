shader_type spatial;
#define ROCK_DEPTH
#include "res://assets/park/spillway_reflection.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#define STONE_SPECULAR 0.28
#include "res://assets/shaders/stone_light.gdshaderinc"

uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float wet_level_m = 0.0;
uniform bool travertine = false;
instance uniform float skin_lift = 0.0;
varying vec3 world_point;
varying vec3 world_face;

void vertex() {
	VERTEX.y += skin_lift;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 p = world_point;
	vec3 face = normalize(world_face);
	float wet = wet_level_m > 0.0 ? 1.0 - smoothstep(-0.35, 0.58, p.y - wet_level_m) : 0.0;
	float moss = 0.0;
	float streak = 0.0;
	if (travertine) {
		vec2 trickle = texture(erosion, p.zy * vec2(0.17, 0.019)).rg;
		streak = smoothstep(0.34, 0.71, trickle.r);
		moss = smoothstep(0.43, 0.79, trickle.g) * (0.91 - 0.51 * streak);
		wet = max(wet, max(0.68 * moss, 0.48 * (1.0 - streak)));
	}
	vec2 shade;
	Surface stone = world_rock(p, face, 0.78, wet, p, IN_SHADOW_PASS ? vec3(0.0) : p - CAMERA_POSITION_WORLD, shade);
	ALBEDO = stone.albedo;
	ALBEDO = mix(ALBEDO, ALBEDO + vec3(0.24, 0.21, 0.16), streak);
	ALBEDO = mix(ALBEDO, vec3(0.096, 0.171, 0.063), moss);
	NORMAL = normalize(mat3(VIEW_MATRIX) * face);
	stone_face = NORMAL;
	stone_lean = (VIEW_MATRIX * vec4(stone.normal, 0.0)).xyz - NORMAL;
	SPECULAR = STONE_SPECULAR;
	ROUGHNESS = mix(STONE_PLAIN_ROUGH, 0.32, wet);
	stone_rougher = stone.roughness - ROUGHNESS;
	AO = stone.occlusion;
	AO_LIGHT_AFFECT = 0.38;
	depth_shade(shade.x, shade.y, AO, AO_LIGHT_AFFECT);
	if (water_bounds.z > 0.0 && p.y < water_plane.z + 8.0) {
		float t = TIME * water_flow_scale;
		float reach = reflected_reach(p) * (1.0 - smoothstep(0.0, 7.0, p.y - water_plane.z));
		vec2 ripple = texture(erosion, p.xz * 0.067 - t * vec2(0.013, 0.085)).rg - 0.45;
		float light = ripple_light(p, ripple, t);
		float facing = 1.0 - smoothstep(0.25, 0.91, face.y);
		ALBEDO *= vec3(1.0) + vec3(0.14, 0.56, 0.64) * reach * facing * light;
	}
}
