shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
stencil_mode write, compare_always, 128;

// Anything people built and wore out. The mesh says what each face is made of
// (tools/blender/machines/kit.py), the scans say what that looks like, and nothing here knows where
// the sun is.
#include "res://assets/shaders/ball_sight.gdshaderinc"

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
// A part of the ball never opens to show the ball.
uniform bool on_ball = false;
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

// Where the ball caved it in, in the space of the mesh, and how wide. Then the way of the blow, as long as the dent is
// deep in shares of its width, and a number of its own that lays the folds.
instance uniform vec4 inst_dent : instance_index(11) = vec4(0.0);
instance uniform vec4 inst_dent_way : instance_index(12) = vec4(0.0);
// The one part that has it, so a wheel or an arm that turns past stays as it is. Below 0: a loose piece, all of it.
instance uniform int inst_dent_part : instance_index(13) = -1;
// 0 while it lives, 1 once it is wreckage: dull, and of the ground it lies on. The older bodies have the same dial.
instance uniform float inst_dim : hint_range(0.0, 1.0), instance_index(14) = 0.0;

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

// The place in the dent before it was struck, in shares of its width: two across the blow, one along it.
varying vec3 dent_at;
varying flat float dent_wide;
varying flat vec3 dent_across;
varying flat vec3 dent_up;

// Sheet metal does not go hollow like clay: it folds along straight lines. Five flat faces meet in ridges.
// Gives how far out this spot lies, how far the next face is, and the slope of its own.
vec4 dent_face(vec2 at) {
	float out_most = -1.0;
	float next = -1.0;
	vec2 slope = vec2(0.0);
	for (int i = 0; i < 5; i++) {
		float turn = float(i) * 1.2566 + 0.35 * sin(float(i) * 4.1 + inst_dent_way.w);
		vec2 face = vec2(cos(turn), sin(turn)) * (1.0 + 0.28 * sin(float(i) * 2.7 + inst_dent_way.w));
		float far = dot(at, face);
		if (far > out_most) {
			next = out_most;
			out_most = far;
			slope = face;
		} else {
			next = max(next, far);
		}
	}
	return vec4(out_most, next, slope);
}

void vertex() {
	dent_wide = inst_dent_part < 0 || int(BONE_INDICES.x) == inst_dent_part ? inst_dent.w : 0.0;
	if (dent_wide > 0.0) {
		vec3 way = normalize(inst_dent_way.xyz);
		dent_across = normalize(cross(way, abs(way.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		dent_up = cross(dent_across, way);
		vec3 off = (VERTEX - inst_dent.xyz) / inst_dent.w;
		dent_at = vec3(dot(off, dent_across), dot(off, dent_up), dot(off, way));
		float cave = clamp(1.0 - dent_face(dent_at.xy).x, 0.0, 1.0) * clamp(1.6 - abs(dent_at.z), 0.0, 1.0);
		VERTEX += inst_dent_way.xyz * inst_dent.w * cave;
	}
	ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}

void fragment() {
	// The light sees it whole: its shadow says that something stands there.
	if (!IN_SHADOW_PASS && !on_ball && sight_open(VERTEX, VIEW, ball_view, FRAGCOORD.xy, near_kept, 0.0)) {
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
	vec3 bump = worked.rgb;
	float bump_depth = 0.7;
	float touched = smoothstep(0.42, 0.62, wear * 0.75 + weak * 0.5);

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
		bump = mix(skin_n.rgb, mix(texture(surface_nr, vec3(UV / 1.6, 4.0)).rgb, worked.rgb, rubbed), gone);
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
		bump = texture(surface_nr, vec3(UV / 1.6, 4.0)).rgb;
		bump_depth = 1.1;
	} else if (kind == RUBBER) {
		float grain = grey(scan(UV, 0.6, 5.0).rgb) / 0.032;
		col = vec3(0.050, 0.047, 0.044) * mix(0.75, 1.3, clamp(grain * 0.6, 0.0, 1.0)) + vec3(0.03) * wear;
		rough = 0.84;
		bump = texture(surface_nr, vec3(UV / 0.6, 5.0)).rgb;
		bump_depth = 0.5;
	} else if (kind == CANVAS || kind == ROPE) {
		// The scan has a seam. Fold the cloth so that only the plain part is used.
		vec2 cloth = vec2(0.03 + 0.34 * abs(fract(UV.x * 0.8) * 2.0 - 1.0), UV.y / 0.5);
		float weave = grey(texture(surface_ah, vec3(cloth, 6.0)).rgb) / 0.14;
		col = (kind == CANVAS ? vec3(0.40, 0.32, 0.21) : vec3(0.27, 0.19, 0.11)) * mix(0.62, 1.25, clamp(weave * 0.6, 0.0, 1.0));
		rough = 0.92;
		bump = texture(surface_nr, vec3(cloth, 6.0)).rgb;
		if (kind == ROPE) {
			float lay = fract((UV.y + UV.x * 0.55) / 0.085);
			float groove = 1.0 - abs(lay * 2.0 - 1.0);
			col *= mix(0.35, 1.1, smoothstep(0.0, 0.45, groove));
			bump.xy += vec2(0.0, (lay - 0.5) * 0.55);
		}
	} else if (kind == TIMBER) {
		vec4 wood = scan(UV, 1.2, 7.0);
		col = wood.rgb * vec3(1.15, 0.98, 0.82);
		col = mix(col, col * 1.5 + 0.02, wear * 0.6 * sky);
		rough = 0.86;
		bump = texture(surface_nr, vec3(UV / 1.2, 7.0)).rgb;
		bump_depth = 1.1;
	} else if (kind == STONE) {
		// Broken out of the ground it stands on.
		col = dust_color * mix(0.55, 1.2, clamp(grey(scan(UV, 0.8, 4.0).rgb) / 0.11, 0.0, 1.0));
		rough = 0.95;
		bump = texture(surface_nr, vec3(UV / 0.8, 4.0)).rgb;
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
			EMISSION = lamp_warm * (1.0 - inst_dim);
		}
	}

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
	}

	// On the ball a thing is small and fast. Paler and with a cream edge it stands off the ball's dark rim and paint.
	if (on_ball) {
		float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		col = mix(col * 1.3 + 0.01, vec3(0.86, 0.78, 0.62), edge * edge * 0.55);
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
			vec2 tilt = (bump.xy * 2.0 - 1.0) * bump_depth;
			NORMAL = normalize(NORMAL + (t * tilt.x + s * tilt.y) * inversesqrt(size));
		}
	}

	if (dent_wide > 0.0 && abs(dent_at.z) < 1.6) {
		vec4 face = dent_face(dent_at.xy);
		float inside = (1.0 - smoothstep(0.97, 1.03, face.x)) * (1.0 - smoothstep(0.6, 1.4, abs(dent_at.z)));
		vec3 way = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(inst_dent_way.xyz, 0.0)).xyz);
		float turned = clamp(-dot(way, NORMAL) * 1.6, 0.0, 1.0) * inside;
		vec3 slope = (VIEW_MATRIX * MODEL_MATRIX * vec4(dent_across * face.z + dent_up * face.w, 0.0)).xyz;
		NORMAL = normalize(NORMAL - normalize(slope) * length(face.zw) * length(inst_dent_way.xyz) * 1.5 * turned);
		// The paint cracks off along the folds and round the rim, ragged like every other chip. Shade sits at the bottom.
		float broken = 0.1 * ragged - 0.02;
		float fold = 1.0 - smoothstep(broken, broken + 0.02, face.x - face.y);
		float rim = 1.0 - smoothstep(broken, broken + 0.02, abs(face.x - 0.95));
		float bare = max(fold * step(0.12, face.x), rim) * step(face.x, 1.05) * step(0.02, turned) * step(abs(dent_at.z), 0.8);
		if (kind == RUBBER || kind == GLASS || kind == ROPE || kind == CANVAS) {
			bare = 0.0;
		}
		col = mix(col * mix(1.0, 0.6, inside * smoothstep(0.9, 0.1, face.x)), bright, bare);
		metal = mix(metal, 0.7, bare);
		rough = mix(rough, 0.38, bare);
	}

	// Dark and light stay apart, so it is still a wreck to look at, but nothing on it is red, white or shiny any more.
	if (inst_dim > 0.0) {
		float light = grey(col);
		vec3 dull = (0.08 + 0.22 * light / (light + 0.2)) * mix(vec3(1.0), dust_color / max(grey(dust_color), 0.001), 0.25);
		col = mix(col, dull, inst_dim);
		rough = mix(rough, 0.92, inst_dim);
		metal *= 1.0 - inst_dim;
	}

	// A batch has no instance uniforms of its own: there the colour's alpha says how much is left.
	float struck = 1.0;
	if (inst_flash_spot.w > 0.0) {
		vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		struck = 1.0 - smoothstep(inst_flash_spot.w * 0.7, inst_flash_spot.w, distance(at, inst_flash_spot.xyz));
	}
	float hit = max(inst_flash_albedo.a * struck, 1.0 - COLOR.a);
	ALBEDO = mix(col, inst_flash_albedo.rgb, clamp(hit, 0.0, 1.0) * 0.55);
	AO = mix(0.35, 1.0, sky);
	AO_LIGHT_AFFECT = 0.35;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.5;
}
