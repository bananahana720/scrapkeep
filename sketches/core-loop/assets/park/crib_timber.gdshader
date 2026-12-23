shader_type spatial;

// A timber crib pier. The model's vertex hue says what each piece is: dark weathered timber,
// rock fill, iron, or the worn cream that marks where the hook takes hold.
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform sampler2D erosion : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 v_local;
varying vec3 v_face;
// The face's level and upward directions as the lens sees them.
varying vec3 v_along;
varying vec3 v_up;

// Broken rock: xy from the stone's middle to here, z the dark of the gap, w which stone.
vec4 rubble(vec2 at) {
	vec2 corner = floor(at - 0.5);
	float first = 9.0;
	float second = 9.0;
	vec2 away = vec2(0.0);
	float who = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 cell = floor(corner + vec2(float(i % 2), float(i / 2)) + 0.5);
		vec3 draw = fract(sin(vec3(dot(cell, vec2(12.99, 78.23)), dot(cell, vec2(39.35, 11.14)), dot(cell, vec2(73.16, 52.24)))) * 43758.55);
		vec2 off = at - (cell + 0.22 + 0.56 * draw.xy);
		float d = length(off);
		if (d < first) {
			second = first;
			first = d;
			away = off;
			who = draw.z;
		} else {
			second = min(second, d);
		}
	}
	return vec4(away, 1.0 - smoothstep(0.0, 0.13, second - first), who);
}

// The wear texture's channels sit high and close together: spread them about 0.5.
vec3 wear(vec2 at) {
	return clamp((texture(erosion, at).rgb - 0.74) * vec3(2.6, 2.6, 6.0) + 0.5, 0.0, 1.0);
}

void vertex() {
	v_local = VERTEX;
	v_face = NORMAL;
	vec3 f = abs(NORMAL);
	bool flat_top = f.y > 0.7;
	v_along = (MODELVIEW_MATRIX * vec4(flat_top || f.x > f.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0), 0.0)).xyz;
	v_up = (MODELVIEW_MATRIX * vec4(flat_top ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0), 0.0)).xyz;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	// Plane of the face: u runs level along it, v up it (or across a top).
	vec3 f = abs(v_face);
	vec2 q = f.y > 0.7 ? v_local.zx : vec2(f.x > f.z ? v_local.z : v_local.x, v_local.y);
	vec3 c = COLOR.rgb;
	float high = max(c.r, max(c.g, c.b));
	float sat = (high - min(c.r, min(c.g, c.b))) / max(high, 0.001);
	float piece = fract(high * 43.0);
	vec3 broad = wear(q * vec2(0.055, 0.085) + piece);
	vec3 fine = wear(q * vec2(0.31, 0.47) + piece * 3.1);
	vec3 albedo;
	float rough = 0.9;
	float metal = 0.0;
	float shade = 1.0;
	float shine = 0.3;
	if (high > 0.42 || sat < 0.3) {
		float rust = smoothstep(0.42, 0.68, 0.6 * broad.r + 0.4 * fine.g);
		vec3 iron = mix(vec3(0.018, 0.017, 0.017), vec3(0.044, 0.023, 0.014), rust) * (0.55 + 0.9 * fine.r);
		float kept = high > 0.42 ? smoothstep(0.16, 0.36, 0.55 * fine.r + 0.45 * broad.g) : 0.0;
		albedo = mix(iron, vec3(0.66, 0.52, 0.29) * (0.8 + 0.34 * fine.g), kept);
		rough = mix(0.55 + 0.3 * rust, 0.72, kept);
		metal = 0.35 * (1.0 - rust) * (1.0 - kept);
	} else if (sat < 0.58) {
		// Broken rock packed between the timbers: lumps of uneven outline, each its own tone, deep
		// black where they do not meet. The fill sits back in the dark; stone spilled into the open
		// (a lighter vertex colour) catches the light.
		// Bent smoothly: the wear texture's sharp cracks would tear the stones apart.
		vec2 bend = q * 4.3 + piece * 9.0;
		vec2 warp = 0.13 * vec2(sin(bend.y) + sin(bend.y * 0.47 + 2.0), sin(bend.x * 0.83) + sin(bend.x * 0.39 + 4.0));
		vec4 stone = rubble(q / vec2(0.82, 0.6) + warp + piece * 7.0);
		if (stone.w < 0.55) {
			// Small stones chinked in where no boulder sits.
			vec4 small = rubble(q / vec2(0.36, 0.28) + 2.0 * warp + piece * 17.0);
			stone = vec4(small.xy, max(stone.z, small.z), small.w);
		}
		vec3 tone = mix(vec3(0.022, 0.020, 0.019), vec3(0.092, 0.072, 0.056), fract(stone.w * 3.7));
		float lift = clamp(high / 0.27, 0.75, 1.55);
		float near = 1.0 - smoothstep(45.0, 130.0, length(VERTEX));
		// Rough broken faces, pitted and grainy.
		float grit = wear(q * 1.3 + stone.w * 9.0).r;
		albedo = tone * (0.75 + 0.5 * stone.w) * (0.92 + 0.16 * broad.r) * (1.0 + 0.7 * (grit - 0.5) * near) * (1.0 - 0.72 * stone.z) * lift * lift;
		shade = 0.6 - 0.3 * stone.z;
		// Broken rock shows flat faces at odd angles, not domes: each stone leans its own way, so the
		// sun picks out one and misses the next.
		vec2 lean = vec2(fract(stone.w * 7.31), fract(stone.w * 13.17)) - 0.5;
		vec2 slope = (1.7 * lean + 0.6 * stone.xy + 0.8 * (vec2(grit, fine.r) - 0.5)) * near;
		NORMAL = normalize(NORMAL + normalize(v_along) * slope.x + normalize(v_up) * slope.y);
	} else {
		// Old timber, dull and dry: faint grain along its length, checks, grey where the weather reaches.
		float grain = wear(vec2(q.x * 0.045 + piece, q.y * 1.1 + 0.35 * broad.r)).g;
		float line = wear(vec2(q.x * 0.11 + 0.4 * piece, q.y * 2.6 + 0.2 * fine.r)).r;
		float check = smoothstep(0.66, 0.82, line) * smoothstep(0.42, 0.66, broad.g);
		// Dark brown where it has stayed sound, silver grey where sun and rain have had it.
		bool crosswise = c.g > 0.7 * c.r;
		float own = clamp((high - 0.05) / 0.065, 0.0, 1.0);
		albedo = mix(vec3(0.030, 0.022, 0.016), vec3(0.070, 0.052, 0.036), own);
		float bleach = smoothstep(0.36, 0.72, broad.r + 0.25 * f.y);
		albedo = mix(albedo, vec3(0.096, 0.088, 0.077), 0.75 * bleach);
		albedo *= 1.0 + 0.6 * (grain - 0.5) + 0.4 * (fine.g - 0.5);
		// A sawn end drinks the weather: darker than the long faces, speckled and split.
		if ((crosswise ? f.x : f.z) > 0.9) {
			float pore = wear(q * 1.7 + piece * 5.0).g;
			albedo *= 0.45 + 0.7 * pore;
			check = max(check, smoothstep(0.62, 0.78, wear(q * vec2(1.9, 0.5) + piece).r));
		}
		albedo *= 1.0 - 0.55 * check;
		shade = 1.0 - 0.25 * check;
		rough = 0.96;
		shine = 0.12;
	}
	// Water comes over the top and runs down in a few narrow ways, darkening timber and stone alike:
	// each run is darkest high up and dries out at its own height. The worn hook marks stay clean.
	if (high <= 0.42 && f.y <= 0.7) {
		float way = q.x / 1.9 + 0.55 * (broad.b - 0.5) + 0.3 * (fine.b - 0.5);
		vec3 draw = fract(sin(vec3(12.99, 78.23, 37.72) * (floor(way) + (f.x > f.z ? 3.0 : 41.0))) * 43758.55);
		float across = smoothstep(0.0, 0.3, 0.5 - abs(fract(way) - 0.5));
		float dry = 2.0 + 20.0 * draw.y;
		float wet = step(draw.x, 0.42) * across * smoothstep(dry, dry + 9.0, v_local.y + 2.0 * (fine.r - 0.5));
		albedo *= 1.0 - (0.2 + 0.2 * draw.z) * wet;
		// Stretches the weather has bleached and stretches that have stayed dark.
		albedo *= 0.82 + 0.36 * smoothstep(0.3, 0.72, wear(q * vec2(0.013, 0.021) + 0.37).r);
	}
	ALBEDO = albedo;
	AO = shade;
	AO_LIGHT_AFFECT = 0.5;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = shine;
}
