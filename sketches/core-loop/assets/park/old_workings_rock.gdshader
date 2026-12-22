shader_type spatial;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Real-scale rock shader for the pit bench cut around old_workings.glb (<= 3.0 m per tile).
// Samples the park's own world_two rock scans directly at real metre scale so the rock
// around the timbered tunnel portal matches the Pit cliff without oversized macro bands.

varying vec3 v_pos;
varying vec3 v_nrm;

float _ow_grain(vec2 cell) {
	vec2 c = floor(cell + 1.5);
	vec3 v = fract(c.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float _ow_patch(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(
		mix(_ow_grain(cell), _ow_grain(cell + vec2(1.0, 0.0)), f.x),
		mix(_ow_grain(cell + vec2(0.0, 1.0)), _ow_grain(cell + vec2(1.0, 1.0)), f.x),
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
	float broad = _ow_patch(v_pos.xz * 0.22 + v_pos.y * 0.15);

	// Strictly <= 3.0 m per tile using the park's shared stone scan stack.
	WorldScan s_a = world_stone(world_beds.y, v_pos, dx, dy, w, 2.4, broad);
	WorldScan s_b = world_stone(world_beds.z, v_pos, dx, dy, w, 1.4, 1.0 - broad);
	WorldScan rock_s = world_blend(s_a, s_b, 0.35 + 0.30 * broad);

	vec3 col = rock_s.ah.rgb * (0.86 + 0.28 * broad);
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(lum) * vec3(0.97, 0.99, 1.03), 0.36);
	vec3 mask = all(greaterThan(COLOR.rgb, vec3(0.995))) ? vec3(0.0) : COLOR.rgb;
	// Dust on ledges/tops, damp near base, subtle crevice shade.
	float dust = clamp(mask.r * smoothstep(0.45, 0.85, max(facet.y, 0.0)), 0.0, 1.0);
	if (dust > 0.01) {
		WorldScan d_s = world_flat(world_floor_layers.x, v_pos.xz, dx.xz, dy.xz, 2.2);
		col = mix(col, d_s.ah.rgb, dust * 0.70);
	}
	col *= (1.0 - 0.22 * clamp(mask.g, 0.0, 1.0)) * (1.0 - 0.20 * clamp(mask.b, 0.0, 1.0));

	float fine_fade = 1.0 - smoothstep(0.03, 0.24, pixel);
	vec3 slope = rock_s.slope - n * dot(n, rock_s.slope);
	vec3 final_n = normalize(n + slope * mix(0.28, 0.78, fine_fade));

	ALBEDO = col;
	NORMAL = normalize(mat3(VIEW_MATRIX) * final_n);
	ROUGHNESS = clamp(rock_s.roughness, 0.74, 0.94);
	SPECULAR = 0.28;
	AO = clamp(1.0 - 0.28 * (1.0 - smoothstep(0.05, 0.45, rock_s.ah.a)), 0.35, 1.0);
	AO_LIGHT_AFFECT = 0.34;
}
