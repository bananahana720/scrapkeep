shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Elite crest material: one surface, one draw, matching worn_surface.gdshader.
// Only the crest's painted beam (kind 0) carries crest_color and its quiet emission;
// straps, post, wheel, socket and fittings stay real unpainted hardware.
#include "res://assets/shaders/ball_sight.gdshaderinc"

uniform sampler2DArray surface_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surface_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 crest_color : source_color = vec3(0.24, 0.55, 1.0);
uniform float emit_energy = 0.0;
uniform vec3 dust_color : source_color = vec3(0.52, 0.33, 0.21);
uniform float dust_amount : hint_range(0.0, 1.0) = 0.28;
uniform float wet : hint_range(0.0, 1.0) = 0.0;

// Kinds packed into UV2.x as (kind + 0.5) / 8.0 by tools/blender/elite_crests.py.
const int PAINTED = 0;
const int STEEL = 1;
const int CAST = 2;
const int RUST = 3;
const int LEATHER = 4;
const int TIMBER = 5;
const int BRASS = 6;
const int CERAMIC = 7;

varying flat vec3 ball_view;

float grey(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec4 scan(vec2 at, float metres, float layer) {
	return texture(surface_ah, vec3(at / metres, layer));
}

void vertex() {
	ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}

void fragment() {
	if (!IN_SHADOW_PASS && sight_open(VERTEX, VIEW, ball_view, FRAGCOORD.xy, near_kept, step(0.62, 1.0 - abs(dot(normalize(NORMAL), VIEW))))) {
		discard;
	}
	int kind = clamp(int(UV2.x * 8.0), 0, 7);
	float edge = clamp(UV2.y, 0.0, 1.0);
	float ao = clamp(COLOR.g, 0.35, 1.0);
	float low = clamp(COLOR.b, 0.0, 1.0);

	vec4 chips = scan(UV, 0.85, 2.0);
	vec4 broad = scan(UV.yx + 0.37, 2.8, 2.0);
	float ragged = scan(UV.yx, 0.35, 2.0).a;
	float weak = clamp(0.58 - 1.4 * grey(chips.rgb) + 0.35 * (0.5 - chips.a) + 0.22 * (0.4 - grey(broad.rgb)), 0.0, 1.0);

	vec4 iron = scan(UV, 1.2, 3.0);
	float iron_tone = grey(iron.rgb) / 0.057;
	vec4 worked = texture(surface_nr, vec3(UV / 0.75, 0.0));
	vec3 bare = vec3(0.58, 0.54, 0.49) * mix(0.68, 1.08, clamp(iron_tone, 0.0, 1.5));
	vec3 bright = vec3(0.82, 0.78, 0.72);
	vec4 rust_a = scan(UV, 1.1, 3.0);
	vec4 rust_b = scan(UV, 1.4, 4.0);
	vec3 rusty = mix(rust_a.rgb * 0.9, rust_b.rgb * 0.85, smoothstep(0.35, 0.6, broad.a));

	vec3 col = bare;
	vec3 emit = vec3(0.0);
	float rough = 0.6;
	float metal = 0.0;
	vec3 bump = worked.rgb;
	float bump_depth = 0.65;

	if (kind == PAINTED) {
		vec4 skin = scan(UV, 1.6, 0.0);
		vec4 skin_n = texture(surface_nr, vec3(UV / 1.6, 0.0));
		// Keep wear tight to the beam's edges so the flat face reads at full brightness from 22 m.
		float hold = edge * (0.55 + 0.85 * ragged) + weak * (0.28 + 0.52 * edge);
		float streak = scan(vec2(UV.x, UV.y * 0.22), 1.1, 2.0).a;
		vec3 fresh = crest_color * mix(0.84, 1.14, clamp(grey(skin.rgb) / 0.12, 0.0, 1.0));
		fresh = mix(fresh, fresh * 0.78 + vec3(0.03), smoothstep(0.42, 0.80, streak) * 0.32);
		float primer = smoothstep(0.62, 0.68, hold);
		float gone = smoothstep(0.74, 0.82, hold);
		float paint_kept = 1.0 - max(primer, gone);
		col = mix(fresh, vec3(0.145, 0.052, 0.030), primer);
		col = mix(col, bare, gone);
		rough = mix(0.50 + 0.14 * (1.0 - skin.a), 0.42, gone);
		metal = mix(0.14, 0.56, gone);
		emit = crest_color * emit_energy * paint_kept;
		bump = mix(skin_n.rgb, worked.rgb, gone);
		bump_depth = 0.55;
	} else if (kind == STEEL) {
		float old = smoothstep(0.56, 0.84, weak + 0.28 * (1.0 - ao));
		col = mix(bare * 1.02, rusty, old * 0.55);
		col = mix(col, bright, edge * (1.0 - old) * 0.55);
		rough = mix(mix(0.50, 0.36, edge), 0.80, old);
		metal = 0.52 * (1.0 - old * 0.6);
		bump_depth = 0.65;
	} else if (kind == CAST) {
		col = vec3(0.055, 0.053, 0.052) * mix(0.76, 1.32, clamp(iron_tone * 0.65, 0.0, 1.0));
		float old = smoothstep(0.58, 0.82, weak + 0.20 * low);
		col = mix(col, rusty * 0.72, old * 0.45);
		col = mix(col, bare * 0.58, edge * ao * 0.22);
		rough = mix(0.68, 0.44, edge * ao);
		metal = mix(0.28, 0.48, edge * ao) * (1.0 - old * 0.45);
		bump_depth = 0.90;
	} else if (kind == RUST) {
		col = mix(rusty, bare * 0.62, edge * ao * 0.5);
		rough = 0.84;
		metal = edge * ao * 0.25;
		bump = texture(surface_nr, vec3(UV / 1.4, 4.0)).rgb;
		bump_depth = 1.0;
	} else if (kind == LEATHER) {
		float grain = grey(scan(UV, 0.45, 5.0).rgb) / 0.032;
		vec3 hide = vec3(0.16, 0.095, 0.058);
		col = hide * mix(0.72, 1.28, clamp(grain * 0.65, 0.0, 1.0)) + vec3(0.04, 0.025, 0.015) * edge;
		rough = mix(0.76, 0.58, edge * 0.6);
		metal = 0.0;
		bump = texture(surface_nr, vec3(UV / 0.45, 5.0)).rgb;
		bump_depth = 0.65;
	} else if (kind == TIMBER) {
		vec4 wood = scan(UV, 1.0, 7.0);
		col = wood.rgb * vec3(1.12, 0.95, 0.78);
		col = mix(col, col * 1.40 + 0.018, edge * 0.55 * ao);
		rough = 0.86;
		metal = 0.0;
		bump = texture(surface_nr, vec3(UV / 1.0, 7.0)).rgb;
		bump_depth = 1.0;
	} else if (kind == BRASS) {
		float dull = smoothstep(0.42, 0.78, weak + 0.48 * (1.0 - ao) - 0.35 * edge);
		col = mix(vec3(0.58, 0.39, 0.16), vec3(0.20, 0.135, 0.068), dull);
		rough = mix(0.32, 0.62, dull);
		metal = mix(0.52, 0.28, dull);
		bump_depth = 0.40;
	} else {
		// Matte glazed porcelain insulators.
		float speck = clamp(grey(chips.rgb) / 0.12, 0.0, 1.0);
		col = vec3(0.78, 0.75, 0.66) * mix(0.88, 1.04, speck);
		rough = 0.34;
		metal = 0.02;
		bump_depth = 0.20;
	}

	// Ambient occlusion from the crest bake keeps crevices deep without dulling the painted face.
	float ao_mul = kind == PAINTED ? mix(0.74, 1.0, ao) : mix(0.50, 1.0, ao);
	col *= ao_mul;

	// Light dust on upward-facing surfaces, minimal on the bright painted beam.
	if (kind != CERAMIC) {
		vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		float lies = smoothstep(0.55, 0.96, dot(NORMAL, up));
		float settle = low * 0.45 + lies * 0.42 + (1.0 - ao) * 0.18;
		float dust_k = kind == PAINTED ? dust_amount * 0.20 : dust_amount * 0.65;
		float dusty = smoothstep(0.38, 0.96, settle + 0.32 * (iron.a - 0.5) - edge * 0.30) * dust_k;
		col = mix(col, dust_color * mix(0.85, 1.1, chips.a), dusty);
		rough = mix(rough, 0.92, dusty);
		metal *= 1.0 - dusty;
		float damp = wet * mix(0.45, 1.0, low);
		col *= mix(1.0, 0.66, damp * (1.0 - metal));
		rough = mix(rough, 0.20, damp * 0.72);
	}

	if (bump_depth > 0.0) {
		vec3 px = dFdx(VERTEX);
		vec3 py = dFdy(VERTEX);
		vec2 ux = dFdx(UV);
		vec2 uy = dFdy(UV);
		vec3 a = cross(py, NORMAL);
		vec3 b = cross(NORMAL, px);
		vec3 t = a * ux.x + b * uy.x;
		vec3 s = a * ux.y + b * uy.y;
		float size = max(dot(t, t), dot(s, s));
		if (size > 1e-12) {
			vec2 tilt = (bump.xy * 2.0 - 1.0) * bump_depth;
			NORMAL = normalize(NORMAL + (t * tilt.x + s * tilt.y) * inversesqrt(size));
		}
	}

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emit;
}
