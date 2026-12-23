shader_type spatial;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Neutral dark-grey basalt shader for real geometric columnar basalt walls and fallen prisms.
// Samples the shared world_two rock scans directly WITHOUT calling basalt_rock(), so there are:
//   - zero drawn procedural horizontal/vertical joint lines competing with real column edges
//   - zero navy-blue multiplier (neutral volcanic grey around sRGB 80, 78, 75)
// Vertex COLOR_0: r = soil/clinker cap mask (0.5..1.5 m earth cap on tops), g = damp base, b = crevice AO.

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
	float broad = _bc_patch(v_pos.xz * 0.065 + v_pos.y * 0.025);
	float fine_var = _bc_patch(v_pos.xz * 0.34 - v_pos.y * 0.11);

	// Sample the shared stone scan stack directly with neutral grey balance (no blue shift, no grid joints).
	WorldScan stone_a = world_stone(world_beds.y, v_pos, dx, dy, w, 5.2, broad);
	WorldScan stone_b = world_stone(world_beds.z, v_pos, dx, dy, w, 3.8, fine_var);
	WorldScan rock_s = world_blend(stone_a, stone_b, 0.35 + 0.35 * broad);

	// Neutral dark-grey basalt matching reynisfjara-basalt-02.jpg (calibrated slightly brighter
	// so Sinkhole's cool shade light keeps rock texture readable instead of crushing to black).
	float lum = dot(rock_s.ah.rgb, vec3(0.299, 0.587, 0.114));
	float detail = clamp(lum * 2.35, 0.56, 1.50);
	vec3 neutral_col = vec3(0.132, 0.126, 0.118) * detail * (0.84 + 0.32 * broad);

	vec3 mask = all(greaterThan(COLOR.rgb, vec3(0.995))) ? vec3(0.0) : paint_in_range(COLOR).rgb;
	// Soil & gravel cap on upper column crowns and sculpted overburden (matches reynisfjara-basalt-02.jpg).
	float soil_w = clamp(mask.r * smoothstep(0.18, 0.70, max(facet.y, 0.0) + mask.r * 0.32), 0.0, 1.0);
	if (soil_w > 0.01) {
		WorldScan soil = world_flat(world_floor_layers.x, v_pos.xz, dx.xz, dy.xz, 2.2);
		float s_lum = dot(soil.ah.rgb, vec3(0.299, 0.587, 0.114));
		vec3 soil_col = mix(vec3(0.165, 0.138, 0.102), soil.ah.rgb * 1.15, 0.55) * clamp(s_lum * 2.4, 0.65, 1.35);
		neutral_col = mix(neutral_col, soil_col, soil_w * 0.88);
		rock_s.slope = mix(rock_s.slope, soil.slope, soil_w * 0.7);
		rock_s.roughness = mix(rock_s.roughness, 0.94, soil_w * 0.85);
	}

	// Moderate neutral darkening at damp base and between-column crevices (never crushed black or navy blue).
	float damp = clamp(mask.g, 0.0, 1.0);
	float crevice = clamp(mask.b, 0.0, 1.0);
	neutral_col *= (1.0 - 0.22 * damp) * (1.0 - 0.26 * crevice);

	float fine_fade = 1.0 - smoothstep(0.03, 0.24, pixel);
	vec3 slope = rock_s.slope - n * dot(n, rock_s.slope);
	vec3 final_n = normalize(n + slope * mix(0.30, 0.78, fine_fade));

	ALBEDO = neutral_col;
	NORMAL = normalize(mat3(VIEW_MATRIX) * final_n);
	ROUGHNESS = mix(clamp(rock_s.roughness, 0.72, 0.94), 0.48, damp * 0.50);
	SPECULAR = mix(0.30, 0.45, damp * 0.35);
	AO = clamp((1.0 - 0.22 * (1.0 - smoothstep(0.05, 0.45, rock_s.ah.a))) * (1.0 - 0.24 * crevice), 0.34, 1.0);
	AO_LIGHT_AFFECT = 0.28;
}
