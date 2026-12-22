shader_type spatial;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Neutral dark-grey basalt for real chamfered, depth-staggered columnar basalt prisms.
// Samples fine rock grain at real scale (<= 2 m per tile) WITHOUT calling basalt_rock(),
// so there are ZERO painted cross-joints, ZERO macro black cracks, and ZERO navy-blue tint.
// Colour is neutral dark grey (~sRGB 78, 76, 74 -> linear ~0.076, 0.072, 0.068).
// Shade tint is left to the park's lighting.
// Vertex COLOR_0: r = dust/lichen mask (upward faces only), g = damp base, b = crevice/per-column variation.

uniform bool loose = false;
varying vec3 v_pos;
varying vec3 v_nrm;

float _bc_grain(vec2 cell) {
	vec2 c = floor(cell + 1.5);
	vec3 v = fract(c.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float _bc_patch(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(
		mix(_bc_grain(cell), _bc_grain(cell + vec2(1.0, 0.0)), f.x),
		mix(_bc_grain(cell + vec2(0.0, 1.0)), _bc_grain(cell + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(v_nrm);
	if (!FRONT_FACING) { n = -n; }
	vec3 facet = world_facet(v_pos, n);
	vec3 w = max(pow(abs(facet), vec3(6.0)) - 0.002, vec3(0.0));
	w /= dot(w, vec3(1.0));

	vec3 dx = dFdx(v_pos);
	vec3 dy = dFdy(v_pos);
	float pixel = max(length(dx), length(dy));

	// Fine basalt crystal/mineral grain at real scale (<= 2.0 m per tile; zero macro cracks).
	WorldScan fine_a = world_stone(world_beds.y, v_pos, dx, dy, w, 1.85, 0.25);
	WorldScan fine_b = world_stone(world_beds.z, v_pos, dx, dy, w, 0.95, 0.72);
	WorldScan grain_s = world_blend(fine_a, fine_b, 0.45);
	float micro = _bc_patch(v_pos.xz * 2.4 + v_pos.y * 1.9);
	float broad = _bc_patch(v_pos.xz * 0.45 + v_pos.y * 0.22);

	// Tightly bounded neutral luminance so scan cracks never paint dark brickwork across a face.
	float scan_lum = dot(grain_s.ah.rgb, vec3(0.299, 0.587, 0.114));
	float detail = mix(0.84, 1.18, clamp(scan_lum * 2.1, 0.0, 1.0)) * (0.91 + 0.18 * micro) * (0.93 + 0.14 * broad);

	// Neutral dark grey (~sRGB 78, 76, 74 -> linear 0.076, 0.072, 0.068).
	vec3 col = vec3(0.076, 0.072, 0.068) * detail;

	vec3 mask = all(greaterThan(COLOR.rgb, vec3(0.995))) ? vec3(0.0) : paint_in_range(COLOR).rgb;
	// Subtle per-column tonal variation baked into COLOR_0.b (0 = normal, >0.5 = deep backing recess).
	float recess = clamp(mask.b, 0.0, 1.0);
	col *= mix(1.06, 0.42, recess);

	// Lichen & volcanic dust ONLY on upward-facing surfaces (never streaking down side faces).
	float up_face = smoothstep(0.62, 0.90, facet.y);
	float dust_w = clamp(mask.r * up_face, 0.0, 1.0);
	if (dust_w > 0.01) {
		float lichen = smoothstep(0.58, 0.85, _bc_patch(v_pos.xz * 1.45 + vec2(3.7, -2.1)));
		vec3 dust_col = mix(vec3(0.145, 0.132, 0.112), vec3(0.132, 0.138, 0.098), lichen * 0.45);
		col = mix(col, dust_col * (0.85 + 0.30 * micro), dust_w * 0.82);
	}

	// Subtle damp band at very bottom where columns meet ground.
	float damp = clamp(mask.g, 0.0, 1.0);
	col *= (1.0 - 0.16 * damp);

	// Keep crisp chamfered prism normals dominant so every single column catches side light.
	float fine_fade = 1.0 - smoothstep(0.02, 0.18, pixel);
	vec3 slope = grain_s.slope - n * dot(n, grain_s.slope);
	vec3 final_n = normalize(n + slope * mix(0.12, 0.38, fine_fade));

	ALBEDO = col;
	NORMAL = normalize(mat3(VIEW_MATRIX) * final_n);
	ROUGHNESS = mix(clamp(mix(0.76, 0.90, grain_s.roughness), 0.72, 0.92), 0.56, damp * 0.4);
	SPECULAR = mix(0.34, 0.46, damp * 0.3);
	AO = clamp(1.0 - 0.55 * recess, 0.25, 1.0);
	AO_LIGHT_AFFECT = 0.22;
}
