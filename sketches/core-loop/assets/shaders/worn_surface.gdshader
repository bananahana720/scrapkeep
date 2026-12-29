shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Anything people built and wore out. The mesh says what each face is made of
// (tools/blender/machines/kit.py), the scans say what that looks like, and nothing here knows where
// the sun is.
#include "res://assets/shaders/ball_sight.gdshaderinc"
#include "res://assets/shaders/craft_pom.gdshaderinc"

uniform sampler2DArray surface_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surface_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 paints[8] : source_color;
// The first paint is a top coat over an older one. It chips off, and the old one shows.
uniform int top_coat = 0;
uniform vec3 undercoat : source_color = vec3(0.80, 0.73, 0.55);
uniform sampler2D digits : filter_linear_mipmap_anisotropic, repeat_disable;
// The ground this stands on, and how much of it they carry.
uniform vec3 dust_color : source_color = vec3(0.52, 0.33, 0.21);
uniform float dust_amount : hint_range(0.0, 1.0) = 0.6;
uniform float wet : hint_range(0.0, 1.0) = 0.0;
// In a crowd the lamp is part of the one mesh. It burns there too.
uniform vec3 lamp_warm : source_color = vec3(1.0, 0.88, 0.62);

// The lamp of the same mesh (machine_lamp.gdshader) has place 3. Without a number of its own each
// material counts from 0, and what one writes is read by the other.
instance uniform vec4 inst_flash_albedo : instance_index(0) = vec4(1.0, 1.0, 0.85, 0.0);
// 0 is the top coat as issued, 1 is all of it gone.
instance uniform float inst_chip : hint_range(0.0, 1.0), instance_index(1) = 0.0;
instance uniform int inst_number : instance_index(2) = 31;
// The place a hit struck, in the world, and how far round it the cream reaches. No reach paints all of it.
instance uniform vec4 inst_flash_spot : instance_index(10) = vec4(0.0);

// Rows of MATERIALS in kit.py.
const int PAINTED = 0;
const int STEEL = 1;
const int CAST = 2;
const int RUST = 3;
const int RUBBER = 4;
const int CANVAS = 5;
const int TIMBER = 6;
const int BRASS = 7;
const int GLASS = 8;
const int ROPE = 9;
const int ENAMEL = 10;
const int NUMBER = 11;
const int STONE = 12;

varying flat vec3 ball_view;

float grey(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Metres to one tile of a scan.
vec4 scan(vec2 at, float metres, float layer) {
	return texture(surface_ah, vec3(at / metres, layer));
}

vec3 unpack_ts_normal(vec3 rgb) {
	return normalize(vec3(rgb.xy * 2.0 - 1.0, max(rgb.z * 2.0 - 1.0, 0.15)));
}

void vertex() {
	ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}

void fragment() {
	// The light sees it whole: its shadow says that something stands there.
	if (!IN_SHADOW_PASS && sight_open(VERTEX, VIEW, ball_view, FRAGCOORD.xy, near_kept, 0.0)) {
		discard;
	}
	float row = UV2.x * 16.0;
	int kind = int(row);
	int paint = clamp(int(UV2.y * 16.0), 0, 7);
	// Within its row, x also carries how near the ground this spot stands.
	float low = clamp((fract(row) - 0.1) / 0.8, 0.0, 1.0);
	vec2 plate = COLOR.rg;
	float wear = kind == NUMBER ? 0.0 : COLOR.r;
	float sky = kind == NUMBER ? 0.85 : COLOR.g;
	float oil = COLOR.b;

	vec4 chips = scan(UV, 1.1, 2.0);
	vec4 broad = scan(UV.yx + 0.37, 4.3, 2.0);
	// 0 where the old skin holds longest, 1 where it lets go first.
	float weak = clamp(0.62 - 1.5 * grey(chips.rgb) + 0.35 * (0.5 - chips.a) + 0.25 * (0.4 - grey(broad.rgb)), 0.0, 1.0);

	// Chips have a ragged edge.
	float ragged = scan(UV.yx, 0.42, 2.0).a;
	// Bare metal borrows its stains from the rust and its scratches from the paint: no scan with seams.
	vec4 iron = scan(UV, 1.6, 3.0);
	float iron_tone = grey(iron.rgb) / 0.057;
	vec4 worked = texture(surface_nr, vec3(UV / 0.9, 0.0));
	vec3 bare = vec3(0.56, 0.525, 0.47) * mix(0.62, 1.0, clamp(iron_tone, 0.0, 1.5));
	vec3 bright = vec3(0.80, 0.76, 0.69);
	vec4 rust_a = scan(UV, 1.2, 3.0);
	vec4 rust_b = scan(UV, 1.6, 4.0);
	vec3 rusty = mix(rust_a.rgb * 0.9, rust_b.rgb * 0.85, smoothstep(0.35, 0.6, broad.a));

	vec3 col = bare;
	float rough = 0.5;
	float metal = 0.0;
	vec3 worked_n = unpack_ts_normal(worked.rgb);
	vec3 bump_n = worked_n;
	float bump_depth = 0.7;
	float touched = smoothstep(0.42, 0.62, wear * 0.75 + weak * 0.5);
	float wet_pore = (kind == STONE || kind == TIMBER || kind == CANVAS || kind == ROPE)
		? 0.62
		: ((kind == ENAMEL || kind == PAINTED || kind == NUMBER) ? 0.16 : 0.28);

	if (kind == PAINTED || kind == ENAMEL || kind == NUMBER) {
		vec4 skin = scan(UV, 2.0, 0.0);
		vec4 skin_n = texture(surface_nr, vec3(UV / 2.0, 0.0));
		float hold = wear * (0.42 + 1.05 * ragged) + weak * 0.62 + low * 0.10;
		vec3 fresh = paints[paint];
		if (paint == top_coat && kind != ENAMEL) {
			vec3 old = undercoat;
			if (kind == NUMBER) {
				float place = floor(plate.x * 2.0);
				float digit = place < 1.0 ? float(inst_number / 10 % 10) : float(inst_number % 10);
				float ink = texture(digits, vec2((digit + fract(plate.x * 2.0)) / 10.0, 1.0 - plate.y)).r;
				ink = smoothstep(0.35, 0.65, ink);
				old = mix(old, vec3(0.035, 0.033, 0.030), ink);
				fresh = mix(fresh, undercoat, ink * 0.92);
			}
			// The old number was never painted over very well.
			float off = hold + inst_chip * 0.72;
			fresh = mix(fresh, old, smoothstep(0.50, 0.53, off));
		}
		fresh *= mix(0.78, 1.18, clamp(grey(skin.rgb) / 0.12, 0.0, 1.0));
		// Rain has washed it paler in streaks, never in dots.
		float streak = scan(vec2(UV.x, UV.y * 0.16), 1.3, 2.0).a;
		fresh = mix(fresh, fresh * 0.72 + vec3(0.035), smoothstep(0.35, 0.75, streak) * 0.45);
		float primer = smoothstep(0.62, 0.66, hold);
		float gone = smoothstep(0.71, 0.76, hold);
		// Handled edges shine, sheltered ones rust.
		float rubbed = smoothstep(0.55, 0.85, wear * sky + 0.25 * (iron.a - 0.5));
		vec3 under = mix(rusty, bare, rubbed);
		if (kind == ENAMEL) {
			primer = smoothstep(0.80, 0.82, hold);
			gone = primer;
			under = vec3(0.035, 0.037, 0.045);
		}
		col = mix(fresh, vec3(0.145, 0.052, 0.030), primer);
		col = mix(col, under, gone);
		rough = mix(kind == ENAMEL ? 0.24 : 0.56 + 0.16 * (1.0 - skin.a), mix(0.82, 0.50, rubbed), gone);
		metal = gone * rubbed * 0.35;
		vec3 rust_n = unpack_ts_normal(texture(surface_nr, vec3(UV / 1.6, 4.0)).rgb);
		vec3 under_n = craft_rnm_mix(rust_n, worked_n, rubbed);
		bump_n = craft_rnm_mix(unpack_ts_normal(skin_n.rgb), under_n, gone);
		bump_depth = kind == ENAMEL ? 0.25 : 0.75;
	} else if (kind == STEEL) {
		float old = smoothstep(0.42, 0.70, weak + 0.35 * (1.0 - sky) - 0.45 * wear);
		col = mix(bare, rusty, old * 0.8);
		float shine = touched * sky;
		col = mix(col, bright, shine * 0.8);
		rough = mix(mix(0.62, 0.46, shine), 0.85, old);
		metal = 0.12 * (1.0 - old);
	} else if (kind == CAST) {
		col = vec3(0.075, 0.072, 0.070) * mix(0.7, 1.35, clamp(iron_tone * 0.6, 0.0, 1.0));
		float old = smoothstep(0.50, 0.75, weak + 0.25 * low);
		col = mix(col, rusty * 0.7, old * 0.7);
		col = mix(col, bare * 0.8, touched * sky);
		rough = mix(0.70, 0.42, touched * sky);
		metal = mix(0.10, 0.35, touched * sky) * (1.0 - old * 0.7);
		bump_depth = 1.0;
	} else if (kind == RUST) {
		col = mix(rusty, bare * 0.6, touched * sky * 0.6);
		rough = 0.86;
		metal = touched * sky * 0.3;
		bump_n = unpack_ts_normal(texture(surface_nr, vec3(UV / 1.6, 4.0)).rgb);
		bump_depth = 1.1;
	} else if (kind == RUBBER) {
		float grain = grey(scan(UV, 0.6, 5.0).rgb) / 0.032;
		col = vec3(0.050, 0.047, 0.044) * mix(0.75, 1.3, clamp(grain * 0.6, 0.0, 1.0)) + vec3(0.03) * wear;
		rough = 0.84;
		bump_n = unpack_ts_normal(texture(surface_nr, vec3(UV / 0.6, 5.0)).rgb);
		bump_depth = 0.5;
	} else if (kind == CANVAS || kind == ROPE) {
		// The scan has a seam. Fold the cloth so that only the plain part is used.
		vec2 cloth = vec2(0.03 + 0.34 * abs(fract(UV.x * 0.8) * 2.0 - 1.0), UV.y / 0.5);
		float weave = grey(texture(surface_ah, vec3(cloth, 6.0)).rgb) / 0.14;
		col = (kind == CANVAS ? vec3(0.40, 0.32, 0.21) : vec3(0.27, 0.19, 0.11)) * mix(0.62, 1.25, clamp(weave * 0.6, 0.0, 1.0));
		rough = 0.92;
		bump_n = unpack_ts_normal(texture(surface_nr, vec3(cloth, 6.0)).rgb);
		if (kind == ROPE) {
			float lay = fract((UV.y + UV.x * 0.55) / 0.085);
			float groove = 1.0 - abs(lay * 2.0 - 1.0);
			col *= mix(0.35, 1.1, smoothstep(0.0, 0.45, groove));
			vec3 lay_n = normalize(vec3(0.0, (lay - 0.5) * 1.1, 1.0));
			bump_n = craft_rnm_blend(bump_n, lay_n);
		}
	} else if (kind == TIMBER) {
		vec4 wood = scan(UV, 1.2, 7.0);
		col = wood.rgb * vec3(1.15, 0.98, 0.82);
		col = mix(col, col * 1.5 + 0.02, wear * 0.6 * sky);
		rough = 0.86;
		bump_n = unpack_ts_normal(texture(surface_nr, vec3(UV / 1.2, 7.0)).rgb);
		bump_depth = 1.1;
	} else if (kind == STONE) {
		// Broken out of the ground it stands on.
		col = dust_color * mix(0.55, 1.2, clamp(grey(scan(UV, 0.8, 4.0).rgb) / 0.11, 0.0, 1.0));
		rough = 0.95;
		bump_n = unpack_ts_normal(texture(surface_nr, vec3(UV / 0.8, 4.0)).rgb);
		bump_depth = 1.2;
	} else if (kind == BRASS) {
		float dull = smoothstep(0.35, 0.75, weak + 0.6 * (1.0 - sky) - 0.5 * wear);
		col = mix(vec3(0.60, 0.40, 0.15), vec3(0.17, 0.115, 0.055), dull);
		rough = mix(0.30, 0.66, dull);
		metal = mix(0.5, 0.25, dull);
		bump_depth = 0.4;
	} else {
		col = vec3(0.020, 0.024, 0.026);
		rough = 0.07;
		bump_depth = 0.0;
		// Glass with the first paint is a lamp, any other is a window.
		if (paint == 0) {
			EMISSION = lamp_warm;
		}
	}

	float damp_film = 0.0;
	if (kind != GLASS) {
		// Grease first, then the dust that sticks to it.
		float greasy = smoothstep(0.15, 0.7, oil + 0.3 * (chips.a - 0.5));
		col = mix(col, vec3(0.022, 0.019, 0.016), greasy * 0.75);
		rough = mix(rough, 0.34, greasy * 0.7);
		metal *= 1.0 - greasy * 0.6;
		vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		float lies = smoothstep(0.45, 0.95, dot(NORMAL, up));
		float settle = low * low * 0.95 + lies * 0.62 + greasy * 0.15 + (1.0 - sky) * 0.18;
		float dusty = smoothstep(0.30, 0.95, settle + 0.40 * (iron.a - 0.5) - wear * 0.35) * dust_amount;
		col = mix(col, dust_color * mix(0.85, 1.1, chips.a), dusty);
		rough = mix(rough, 0.93, dusty);
		metal *= 1.0 - dusty;
		float damp = wet * mix(0.55, 1.0, low);
		col *= mix(1.0, 0.62, damp * (1.0 - metal));
		rough = mix(rough, 0.18, damp * 0.75);
		damp_film = damp * (1.0 - 0.45 * dusty);
	}

	// The scan's own relief, laid along the metres of UV. No tangents, so a batch needs none.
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
			vec2 tilt = (bump_n.xy / max(bump_n.z, 0.35)) * bump_depth;
			NORMAL = normalize(NORMAL + (t * tilt.x + s * tilt.y) * inversesqrt(size));
		}
	}

	// A batch has no instance uniforms of its own: there the colour's alpha says how much is left.
	float struck = 1.0;
	if (inst_flash_spot.w > 0.0) {
		vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		struck = 1.0 - smoothstep(inst_flash_spot.w * 0.7, inst_flash_spot.w, distance(at, inst_flash_spot.xyz));
	}
	float hit = max(inst_flash_albedo.a * struck, 1.0 - COLOR.a);
	vec3 world_n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = mix(col, inst_flash_albedo.rgb, clamp(hit, 0.0, 1.0) * 0.55);
	AO = mix(0.35, 1.0, sky);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = craft_specular_aa_roughness(world_n, rough, 0.35, 0.18);
	vec2 wet_cc = craft_wet_clearcoat(damp_film, wet_pore);
	CLEARCOAT = wet_cc.x;
	CLEARCOAT_ROUGHNESS = wet_cc.y;
	METALLIC = metal;
	SPECULAR = 0.5;
}
