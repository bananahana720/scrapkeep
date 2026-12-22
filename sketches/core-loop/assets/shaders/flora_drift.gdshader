// Dry leaves coming off a crown: each tumbles down on the wind, lies where it lands
// for a moment and is gone. The instance stands where its leaf lets go;
// INSTANCE_CUSTOM is (where in the fall it starts, metres to the ground where it
// lands, how yellow it is, its own luck).
shader_type spatial;
render_mode cull_disabled, shadows_disabled, alpha_to_coverage;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Held down and cooled: under the low warm sun the atlas brown turns a pickup orange.
uniform vec3 tint = vec3(0.5, 0.55, 0.56);
uniform float fall_s = 7.0;		// seconds from twig to ground, give or take
uniform float carry = 1.8;		// metres the wind takes a leaf on the way down
// What a yellow leaf is beside the brown one the sheet paints.
uniform vec3 yellow = vec3(1.15, 0.98, 0.5);
uniform float through = 0.3;

// The same wind as the plants' (flora.gdshaderinc) and flora.gd.
const vec2 WIND = vec2(0.82, 0.57);
const float LANDS_AT = 0.82;

varying flat float gold;

mat3 turned(vec3 axis, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	vec3 t = axis * (1.0 - c);
	return mat3(
		t.x * axis + vec3(c, s * axis.z, -s * axis.y),
		t.y * axis + vec3(-s * axis.z, c, s * axis.x),
		t.z * axis + vec3(s * axis.y, -s * axis.x, c));
}

void vertex() {
	float luck = INSTANCE_CUSTOM.w;
	gold = INSTANCE_CUSTOM.z;
	float t = fract(TIME / (fall_s * (0.75 + 0.6 * luck)) + INSTANCE_CUSTOM.x);
	float fallen = min(t / LANDS_AT, 1.0);
	float phase = INSTANCE_CUSTOM.x * TAU;
	// A leaf swings from side to side as it drops, and drops faster mid swing.
	float swing = sin(fallen * (13.0 + 6.0 * luck) + phase);
	vec3 way = vec3(WIND.x, 0.0, WIND.y) * carry * fallen
			+ vec3(-WIND.y, 0.0, WIND.x) * swing * 0.28 * (1.0 - fallen);
	way.y = -INSTANCE_CUSTOM.y * (fallen + 0.025 * sin(fallen * (26.0 + 12.0 * luck) + phase * 2.0) * (1.0 - fallen));
	float spin = TIME * (2.2 + 2.6 * luck) + phase;
	mat3 aloft = turned(normalize(vec3(0.8, 0.3 + luck, 0.5)), spin);
	mat3 flat_on_ground = turned(vec3(0.0, 1.0, 0.0), phase) * turned(vec3(1.0, 0.0, 0.0), -PI * 0.5);
	float settle = smoothstep(0.93, 1.0, fallen);
	float size = smoothstep(0.0, 0.04, t) * (1.0 - smoothstep(0.96, 1.0, t));
	vec3 local = (settle > 0.5 ? flat_on_ground : aloft) * VERTEX * size;
	vec3 normal = (settle > 0.5 ? flat_on_ground : aloft) * NORMAL;
	mat3 back = transpose(mat3(MODEL_MATRIX));
	VERTEX = local + back * way + vec3(0.0, settle * 0.012, 0.0);
	NORMAL = normal;
	UV = vec2(0.5 + 0.25 * step(0.5, luck), 0.75) + UV * 0.25;
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec4 tex = texture(albedo_tex, UV);
	ALPHA = tex.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(albedo_tex, 0));
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 colour = tex.rgb * mix(tint, yellow, gold);
	ALBEDO = colour;
	ROUGHNESS = 0.9;
	SPECULAR = 0.08;
	BACKLIGHT = colour * through;
}
