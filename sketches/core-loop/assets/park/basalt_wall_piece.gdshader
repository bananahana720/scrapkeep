shader_type spatial;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Dark grey to rust-brown volcanic basalt for packed cliff-face wall pieces (sk_basalt_wall_*).
// Colour follows lava-tube-interior-00/02: warm dark charcoal streaked with iron-oxide rust-brown.
// Never fights the park's shade light (navy tint is fixed on the Sinkhole's branch).
// Fine mineral grain at real scale (<= 2.0 m per tile); zero painted cross-joints.
// Hash cells use floor(cell + 1.5) to avoid the world_patch rounding fault.
// Vertex COLOR_0: r = rust-oxide streak / top dust weight, g = damp base, b = crevice / back-rank depth.

varying vec3 v_pos;
varying vec3 v_nrm;

float _bw_grain(vec2 cell) {
	vec2 c = floor(cell + 1.5);
	vec3 v = fract(c.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float _bw_patch(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(
		mix(_bw_grain(cell), _bw_grain(cell + vec2(1.0, 0.0)), f.x),
		mix(_bw_grain(cell + vec2(0.0, 1.0)), _bw_grain(cell + vec2(1.0, 1.0)), f.x),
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

	// Fine volcanic mineral grain at real scale (<= 2.0 m per tile; no macro brickwork cracks).
	WorldScan fine_a = world_stone(world_beds.y, v_pos, dx, dy, w, 1.95, 0.18);
	WorldScan fine_b = world_stone(world_beds.z, v_pos, dx, dy, w, 0.92, 0.64);
	WorldScan grain_s = world_blend(fine_a, fine_b, 0.44);
	float micro = _bw_patch(v_pos.xz * 2.5 + v_pos.y * 1.8);
	float streak = _bw_patch(vec2(v_pos.x * 0.85 + v_pos.z * 0.85, v_pos.y * 0.14));
	float broad = _bw_patch(v_pos.xz * 0.32 + v_pos.y * 0.18);

	// Rich volcanic grain & contrast so 3 m close-ups read as real rough basalt, not smooth matte sticks.
	float scan_lum = dot(grain_s.ah.rgb, vec3(0.299, 0.587, 0.114));
	float detail = mix(0.72, 1.28, clamp(scan_lum * 2.1, 0.0, 1.0)) * (0.86 + 0.28 * micro) * (0.90 + 0.20 * broad);

	// Dark charcoal-grey basalt base (~sRGB 76, 72, 70) + warm iron-oxide rust-brown mineral streaks
	// matching lava-tube-interior-00.jpg. Never fights the park's shade light.
	vec3 charcoal = vec3(0.072, 0.068, 0.064);
	vec3 rust_brown = vec3(0.165, 0.095, 0.058);
	vec3 ochre_streak = vec3(0.195, 0.132, 0.088);
	vec3 mask = all(greaterThan(COLOR.rgb, vec3(0.995))) ? vec3(0.0) : COLOR.rgb;

	float rust_w = clamp(mask.r * (0.32 + 0.78 * streak), 0.0, 0.85);
	float ochre_w = smoothstep(0.66, 0.92, streak * mask.r + 0.18 * broad);
	vec3 col = mix(charcoal, rust_brown, rust_w);
	col = mix(col, ochre_streak, ochre_w * 0.42) * detail;

	// Natural inter-column depth recess occlusion (back rank / cross-joint base / backing wall).
	float recess = clamp(mask.b, 0.0, 1.0);
	col *= mix(1.04, 0.28, recess);

	// Dust and subtle ochre mineral sediment ONLY on upward-facing staircase tops.
	float up_face = smoothstep(0.62, 0.90, facet.y);
	if (up_face > 0.01) {
		float dust_n = _bw_patch(v_pos.xz * 1.4 + vec2(4.1, -2.3));
		vec3 dust_col = mix(vec3(0.148, 0.128, 0.104), vec3(0.132, 0.108, 0.080), dust_n);
		col = mix(col, dust_col * (0.84 + 0.32 * micro), up_face * 0.72);
	}

	// Subtle damp band at very foot of cliff.
	float damp = clamp(mask.g, 0.0, 1.0);
	col *= (1.0 - 0.18 * damp);

	// Strong fine grain normal relief while keeping crisp chamfered prism normals dominant at 60 m.
	float fine_fade = 1.0 - smoothstep(0.04, 0.35, pixel);
	vec3 slope = grain_s.slope - n * dot(n, grain_s.slope);
	vec3 final_n = normalize(n + slope * mix(0.32, 0.78, fine_fade));

	ALBEDO = col;
	NORMAL = normalize(mat3(VIEW_MATRIX) * final_n);
	ROUGHNESS = mix(clamp(mix(0.74, 0.94, grain_s.roughness), 0.70, 0.95), 0.52, damp * 0.45);
	SPECULAR = mix(0.34, 0.48, damp * 0.30);
	AO = clamp(1.0 - 0.65 * recess, 0.20, 1.0);
	AO_LIGHT_AFFECT = 0.28;
}
