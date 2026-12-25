// The ring at the start of a cable, built like the bowl's great wheels: bent ash in eight lengths, the grain running
// round, dark iron straps over four of the joints, and two worn cream bars on each side where the hook takes hold.
// Where it stands before the ball or at the lens, hoop_fade.gd gives it the paint that thins: this one, seen through.
#include "res://assets/shaders/hoop_mark.gdshaderinc"

#ifdef HOOP_THINS
instance uniform float hoop_alpha = 1.0;
#endif

uniform sampler2D ash : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ash_bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D ash_rough : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D cast_metal : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 iron : source_color = vec3(0.30, 0.30, 0.305);
uniform vec3 cream : source_color = vec3(0.93, 0.87, 0.72);

const float INNER_M = 3.5;
const float OUTER_M = 4.2;
const float HALF_M = 0.4;
const float LENGTHS = 8.0;
const float STRAP_HALF_M = 0.36;
const float WOOD_TILE_M = 3.0;
const float CAST_TILE_M = 2.4;

varying vec3 at;
varying float size;

void vertex() {
	at = VERTEX;
	size = length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	// The model's own normals run round the edges. The timber is sawn square, and bent along the ring.
	float out_m = length(at.xy);
	vec3 flat_face = normalize(cross(dFdy(at), dFdx(at)));
	mat3 to_eye = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	flat_face *= -sign(dot(to_eye * flat_face, VERTEX));
	float turn = atan(at.y, at.x) / TAU + 0.5;
	bool cheek = abs(flat_face.z) > 0.6;
	float across = cheek ? out_m : at.z + 9.0;

	// Every length of ash is its own piece: another tone, another part of the grain.
	float piece = floor(turn * LENGTHS);
	float in_piece = fract(turn * LENGTHS);
	float draw = fract(sin(piece * 12.99 + 4.1) * 43758.55);
	vec2 wood_at = vec2(turn * TAU * 0.5 * (INNER_M + OUTER_M), across) * size / WOOD_TILE_M + vec2(draw * 7.0, draw * 3.0);
	vec3 wood = texture(ash, wood_at).rgb;
	float patchy = texture(ash_rough, wood_at * 0.23).r;
	float grey = dot(wood, vec3(0.3, 0.6, 0.1));
	vec3 albedo = wood * mix(vec3(0.47, 0.36, 0.25), vec3(0.72, 0.60, 0.46), draw * 0.6 + 0.4 * smoothstep(0.3, 0.8, patchy));
	albedo *= mix(0.45, 1.25, smoothstep(0.38, 0.74, grey));
	float rough = mix(0.72, 0.95, texture(ash_rough, wood_at).r);
	float metal = 0.0;

	// Hooks and shells have rubbed the edges down to pale wood, unevenly.
	float edge = min(min(out_m - INNER_M, OUTER_M - out_m) + (cheek ? 0.0 : 1.0), (HALF_M - abs(at.z)) + (cheek ? 1.0 : 0.0));
	float rubbed = 1.0 - smoothstep(0.05, 0.17, edge + (patchy - 0.5) * 0.25 - (grey - 0.55) * 0.2);
	albedo = mix(albedo, vec3(0.86, 0.72, 0.50) * (0.5 + 0.7 * grey), 0.8 * rubbed);

	// The joints, and grime beside each strap.
	float from_joint = min(in_piece, 1.0 - in_piece) / LENGTHS * TAU * out_m;
	albedo *= mix(0.22, 1.0, smoothstep(0.012, 0.035, from_joint));
	float quarter = fract(turn * 4.0) - 0.5;
	float from_strap = abs(quarter) / 4.0 * TAU * out_m;
	albedo *= mix(0.5, 1.0, smoothstep(STRAP_HALF_M, STRAP_HALF_M + 0.16, from_strap));

	float paint = hoop_mark(at) * smoothstep(0.28, 0.46, grey + 0.25 * patchy);
	albedo = mix(albedo, cream, 0.9 * paint);

	// Straps, bolts and the shackle on top stand proud of the wood.
	float proud = max(step(HALF_M + 0.004, abs(at.z)), step(OUTER_M + 0.004, out_m));
	if (proud > 0.5) {
		// Only the hammered surface of the casting is taken, with a breath of its rust.
		vec3 cast = texture(cast_metal, vec2(quarter / 4.0 * TAU * out_m, across) * size / CAST_TILE_M).rgb;
		cast = mix(iron * (0.35 + 1.9 * dot(cast, vec3(0.3, 0.6, 0.1))), cast, 0.08);
		bool strap = from_strap < STRAP_HALF_M + 0.01 && out_m < OUTER_M + 0.08;
		float rim = strap ? smoothstep(STRAP_HALF_M - 0.07, STRAP_HALF_M - 0.015, from_strap) : 0.0;
		bool bolt = abs(at.z) > HALF_M + 0.062 && out_m < OUTER_M;
		albedo = cast * (bolt ? 1.4 : 0.85);
		albedo = mix(albedo, cast * 1.9, 0.8 * rim);
		rough = bolt ? 0.42 : 0.58;
		metal = 0.35;
		NORMAL = normalize(to_eye * flat_face);
	} else {
		vec2 spoke = at.xy / out_m;
		float side = sign(dot(flat_face.xy, spoke)) * sqrt(max(1.0 - flat_face.z * flat_face.z, 0.0));
		NORMAL = normalize(to_eye * vec3(spoke * side, flat_face.z));
		TANGENT = normalize(to_eye * vec3(-spoke.y, spoke.x, 0.0));
		BINORMAL = cross(NORMAL, TANGENT);
		NORMAL_MAP = texture(ash_bumps, wood_at).rgb;
		NORMAL_MAP_DEPTH = 1.2;
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
#ifdef HOOP_THINS
	ALPHA = clamp(hoop_alpha, 0.0, 1.0);
#endif
}
