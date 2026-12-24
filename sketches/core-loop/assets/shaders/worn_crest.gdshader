shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Elite crest material: one surface, one draw, matching worn_surface.gdshader.
// Only the crest's painted primary faces (kind 0) carry crest_color and very quiet emission;
// straps, posts, wheels, sockets and fittings stay real unpainted hardware.
// Wear concentrates irregularly at 3D corners and strap/clamp contact spots — never as a
// uniform primer line along straight edges.
#include "res://assets/shaders/ball_sight.gdshaderinc"

uniform sampler2DArray surface_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surface_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 crest_color : source_color = vec3(0.24, 0.55, 1.0);
uniform float emit_energy = 0.0;
uniform vec3 dust_color : source_color = vec3(0.52, 0.33, 0.21);
uniform float dust_amount : hint_range(0.0, 1.0) = 0.26;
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
varying vec3 v_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 cell_next(vec2 cell, vec2 corner) {
	return floor(cell + corner + 0.5);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(cell_next(i, vec2(1.0, 0.0)));
	float c = hash21(cell_next(i, vec2(0.0, 1.0)));
	float d = hash21(cell_next(i, vec2(1.0, 1.0)));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int k = 0; k < 4; k++) {
		v += amp * vnoise(p);
		p = p * 2.03 + vec2(17.1, 31.7);
		amp *= 0.5;
	}
	return v;
}

float grey(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec4 scan(vec2 at, float metres, float layer) {
	return texture(surface_ah, vec3(at / metres, layer));
}

void vertex() {
	ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	v_pos = VERTEX;
}

void fragment() {
	if (!IN_SHADOW_PASS && sight_open(VERTEX, VIEW, ball_view, FRAGCOORD.xy, near_kept, step(0.62, 1.0 - abs(dot(normalize(NORMAL), VIEW))))) {
		discard;
	}
	int kind = clamp(int(UV2.x * 8.0), 0, 7);
	float corner = clamp(UV2.y, 0.0, 1.0);
	float ao = clamp(COLOR.g, 0.32, 1.0);
	float low = clamp(COLOR.b, 0.0, 1.0);

	vec4 chips = scan(UV, 0.72, 2.0);
	vec4 broad = scan(UV.yx + 0.37, 2.4, 2.0);
	float ragged = scan(UV * 1.9 + 0.19, 0.36, 2.0).a;
	float weak = clamp(0.55 - 1.3 * grey(chips.rgb) + 0.36 * (0.5 - chips.a) + 0.24 * (0.4 - grey(broad.rgb)), 0.0, 1.0);

	vec4 iron = scan(UV, 1.2, 3.0);
	float iron_tone = grey(iron.rgb) / 0.057;
	vec4 worked = texture(surface_nr, vec3(UV / 0.75, 0.0));
	vec3 bare = vec3(0.60, 0.56, 0.51) * mix(0.70, 1.10, clamp(iron_tone, 0.0, 1.5));
	vec3 bright = vec3(0.84, 0.80, 0.74);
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
		vec4 skin = scan(UV, 1.5, 0.0);
		vec4 skin_n = texture(surface_nr, vec3(UV / 1.5, 0.0));
		// Sun-fade towards the top of the beam so the crest reads weathered instead of plastic.
		float top_fade = smoothstep(0.22, 0.88, 1.0 - low);
		vec3 fresh = crest_color * mix(0.82, 1.14, clamp(grey(skin.rgb) / 0.12, 0.0, 1.0));
		fresh = mix(fresh, mix(fresh, vec3(0.82, 0.84, 0.86), 0.24), top_fade * 0.55);

		// Long crisp bare-steel scratches (clearly visible at 5 m, vanish cleanly at 12 m).
		vec2 p_u = UV * 2.2 + v_pos.xy * 1.1;
		float n_a = vnoise(vec2(p_u.x * 1.6 + p_u.y * 0.45, p_u.y * 19.0 - p_u.x * 3.8));
		float n_b = vnoise(vec2(p_u.x * 1.3 - p_u.y * 0.55 + 7.4, p_u.y * 23.0 + p_u.x * 4.9));
		float env_a = smoothstep(0.42, 0.68, fbm(p_u * 1.4 + vec2(3.1, 9.2)));
		float env_b = smoothstep(0.45, 0.72, fbm(p_u * 1.7 + vec2(11.4, 2.7)));
		float scratch = max(smoothstep(0.79, 0.86, n_a) * env_a, smoothstep(0.80, 0.87, n_b) * env_b * 0.9);

		// Subtle vertical rain grime below the top edge and around straps.
		float grime_col = fbm(vec2(UV.x * 7.5 + v_pos.x * 2.5, UV.y * 1.8));
		float rub_grime = smoothstep(0.22, 0.78, corner) * 0.45;
		float dirt_run = smoothstep(0.50, 0.80, grime_col) * (smoothstep(0.25, 0.86, low) * 0.22 + rub_grime * 0.24);

		// Sparse, irregular bare-steel chips clearly visible at 5 m — concentrated at strap-rub
		// spots (corner) and lower corners (low), never a straight-edge border outline.
		float low_bias = smoothstep(0.35, 0.92, low);
		float chip_noise = fbm(UV * 6.5 + v_pos.xz * 2.2) * 0.72 + fbm(UV * 17.0 + 4.3) * 0.28;
		float strap_zone = corner * (0.35 + 0.45 * low_bias);
		float chip_field = chip_noise * (0.85 + 0.24 * low_bias) + strap_zone * 0.20;
		float gone = smoothstep(0.73, 0.77, chip_field);
		// Small patchy oxide primer strictly inside the ragged rim of deep chips.
		float primer = smoothstep(0.69, 0.73, chip_field) * (1.0 - gone) * smoothstep(0.46, 0.68, fbm(UV * 14.0 + 9.1));
		float paint_kept = 1.0 - max(primer, gone);

		col = mix(fresh, vec3(0.19, 0.14, 0.095), dirt_run);
		col = mix(col, vec3(0.18, 0.062, 0.032), primer);
		col = mix(col, bare * 0.78, gone);
		col = mix(col, bright * 0.96, scratch * 0.92 * paint_kept);
		rough = mix(0.58 + 0.16 * (1.0 - skin.a), 0.34, max(gone, scratch * 0.9));
		metal = mix(0.08, 0.66, max(gone, scratch * 0.9));
		emit = crest_color * emit_energy * paint_kept * (1.0 - dirt_run * 0.5);
		bump = mix(skin_n.rgb, worked.rgb, gone);
		bump_depth = 0.55;
	} else if (kind == STEEL) {
		float old = smoothstep(0.58, 0.86, weak + 0.28 * (1.0 - ao));
		col = mix(bare * 1.02, rusty, old * 0.50);
		col = mix(col, bright, corner * (1.0 - old) * 0.55);
		rough = mix(mix(0.48, 0.34, corner), 0.80, old);
		metal = 0.56 * (1.0 - old * 0.6);
		bump_depth = 0.65;
	} else if (kind == CAST) {
		col = vec3(0.048, 0.046, 0.045) * mix(0.76, 1.32, clamp(iron_tone * 0.65, 0.0, 1.0));
		float old = smoothstep(0.58, 0.82, weak + 0.20 * low);
		col = mix(col, rusty * 0.70, old * 0.42);
		col = mix(col, bare * 0.56, corner * ao * 0.22);
		rough = mix(0.68, 0.44, corner * ao);
		metal = mix(0.28, 0.48, corner * ao) * (1.0 - old * 0.45);
		bump_depth = 0.90;
	} else if (kind == RUST) {
		col = mix(rusty, bare * 0.60, corner * ao * 0.45);
		rough = 0.84;
		metal = corner * ao * 0.25;
		bump = texture(surface_nr, vec3(UV / 1.4, 4.0)).rgb;
		bump_depth = 1.0;
	} else if (kind == LEATHER) {
		float grain = grey(scan(UV, 0.45, 5.0).rgb) / 0.032;
		vec3 hide = vec3(0.15, 0.088, 0.052);
		col = hide * mix(0.72, 1.28, clamp(grain * 0.65, 0.0, 1.0)) + vec3(0.04, 0.025, 0.015) * corner;
		rough = mix(0.78, 0.60, corner * 0.6);
		metal = 0.0;
		bump = texture(surface_nr, vec3(UV / 0.45, 5.0)).rgb;
		bump_depth = 0.65;
	} else if (kind == TIMBER) {
		vec4 wood = scan(UV, 1.0, 7.0);
		col = wood.rgb * vec3(1.12, 0.95, 0.78);
		col = mix(col, col * 1.38 + 0.018, corner * 0.45 * ao);
		rough = 0.86;
		metal = 0.0;
		bump = texture(surface_nr, vec3(UV / 1.0, 7.0)).rgb;
		bump_depth = 1.0;
	} else if (kind == BRASS) {
		float dull = smoothstep(0.42, 0.78, weak + 0.48 * (1.0 - ao) - 0.35 * corner);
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

	// Stronger AO contrast so lit and shaded sides clearly separate.
	float ao_mul = kind == PAINTED ? mix(0.68, 1.0, ao) : mix(0.48, 1.0, ao);
	col *= ao_mul;

	// Light dust on upward-facing surfaces.
	if (kind != CERAMIC) {
		vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		float lies = smoothstep(0.55, 0.96, dot(NORMAL, up));
		float settle = low * 0.42 + lies * 0.40 + (1.0 - ao) * 0.18;
		float dust_k = kind == PAINTED ? dust_amount * 0.18 : dust_amount * 0.55;
		float dusty = smoothstep(0.40, 0.96, settle + 0.30 * (iron.a - 0.5) - corner * 0.25) * dust_k;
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
