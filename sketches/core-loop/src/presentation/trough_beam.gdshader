shader_type spatial;
render_mode diffuse_burley;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"

// The beams and the iron under the trough. UV is metres along the beam and across it, so the grain always runs the
// way the tree grew. UV2.x is this beam's own luck, UV2.y is 1 on a sawn end. The colour's alpha is how dry it is.
uniform sampler2DArray boards_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray boards_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool iron = false;

const float BOARD_M = 2.0;
const float WIDE_M = 0.2;
const float IRON_LAYER = 7.0;

float dice(float x) {
	return fract(sin(x * 127.1 + 3.7) * 43758.5453);
}

float cloud(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(dice(cell.x + cell.y * 57.0), dice(cell.x + 1.0 + cell.y * 57.0), f.x),
		mix(dice(cell.x + cell.y * 57.0 + 57.0), dice(cell.x + cell.y * 57.0 + 58.0), f.x), f.y);
}

void fragment() {
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy) || (!IN_SHADOW_PASS && lens_cut(VERTEX, FRAGCOORD.xy))) {
		discard;
	}
	float luck = UV2.x;
	// Wider than one scanned board, so it is laid back and forth across the face.
	float fold = fract(UV.y / (WIDE_M * 2.0) + luck) * 2.0 - 1.0;
	vec2 grain = vec2(mix(0.03, 0.97, abs(fold)), UV.x / BOARD_M + luck * 7.0);
	vec2 scale = vec2(0.94 / WIDE_M, 1.0 / BOARD_M);
	float layer = iron ? IRON_LAYER : floor(dice(luck) * 7.0);
	vec2 dx = dFdx(UV.yx);
	vec2 dy = dFdy(UV.yx);
	vec4 ah = textureGrad(boards_ah, vec3(grain, layer), dx * scale, dy * scale);
	vec4 nr = textureGrad(boards_nr, vec3(grain, layer), dx * scale, dy * scale);
	vec2 bump = (nr.xy * 2.0 - 1.0) * vec2(sign(fold), -1.0);
	float light = dot(ah.rgb, vec3(0.3, 0.59, 0.11));
	float worn = mix(0.75, 1.1, clamp(dot(COLOR.rgb, vec3(0.3, 0.59, 0.11)) * 2.0, 0.0, 1.0));
	vec3 colour;
	if (iron) {
		colour = ah.rgb * vec3(0.34, 0.26, 0.215) * worn;
	} else {
		float tone = mix(0.55, 1.15, dice(luck + 0.3));
		colour = mix(vec3(light), ah.rgb, mix(0.3, 0.75, dice(luck + 0.6))) * vec3(0.96, 0.96, 0.95) * tone * worn;
		colour = mix(colour, colour * vec3(0.62, 0.54, 0.45), UV2.y);
	}
	// Water from a leak above runs down the timber in streaks and keeps it black, with slime beside them.
	float runs = cloud(vec2(UV.y * 9.0 + luck * 20.0, UV.x * 0.22)) * 0.65 + cloud(vec2(UV.y * 27.0, UV.x * 0.5)) * 0.35;
	float wet = (1.0 - COLOR.a) * smoothstep(0.30, 0.52, runs);
	float slime = (1.0 - COLOR.a) * smoothstep(0.30, 0.38, runs) * (1.0 - smoothstep(0.42, 0.52, runs));
	colour *= mix(1.0, 0.5, 1.0 - COLOR.a) * mix(1.0, 0.45, wet);
	colour = mix(colour, vec3(0.040, 0.062, 0.022) * (0.5 + light * 1.5), slime * 0.5);
	vec3 n = normalize(NORMAL);
	vec3 px_x = cross(dFdy(VERTEX), n);
	vec3 px_y = cross(n, dFdx(VERTEX));
	vec3 across = px_x * dx.x + px_y * dy.x;
	vec3 along = px_x * dx.y + px_y * dy.y;
	float size = inversesqrt(max(max(dot(across, across), dot(along, along)), 1e-12));
	float close = 1.0 - smoothstep(0.01, 0.05, max(length(dx), length(dy)));
	NORMAL = normalize(n + (across * bump.x + along * bump.y) * size * close);
	ALBEDO = colour;
	ROUGHNESS = mix(iron ? 0.55 + nr.a * 0.3 : 0.62 + nr.a * 0.35, 0.22, wet * 0.8);
	METALLIC = iron ? 0.35 : 0.0;
	SPECULAR = 0.35;
}
