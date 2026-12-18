shader_type spatial;
#include "res://assets/park/spillway_reflection.gdshaderinc"

// Dipping beds continue across the broken cap, the shaded underside and the two abutments.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float wet_level_m = 0.0;
uniform bool travertine = false;
instance uniform float skin_lift = 0.0;
varying vec3 world_point;
varying vec3 world_plane;

void vertex() {
	VERTEX.y += skin_lift;
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_plane = MODEL_NORMAL_MATRIX * NORMAL;
}

// Most of a wall uses one projection. Take derivatives before branching so
// the shoulder where two projections meet keeps the same mip levels.
vec3 rock_face(vec2 uv, float weight) {
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	if (weight == 0.0) {
		return vec3(0.0);
	}
	return textureGrad(erosion, uv, dx, dy).rgb * weight;
}

void fragment() {
	vec3 p = world_point;
	vec3 face = normalize(world_plane);
	vec2 shelf = p.xz + vec2(0.31, -0.24) * p.y;
	float fold = texture(erosion, shelf * 0.0053).r;
	float eddy = texture(erosion, shelf.yx * 0.018 + 0.63).r;
	vec3 dip = vec3(0.149, 1.0, -0.087);
	float bed = dot(p, dip) + 3.35 * fold + 1.49 * eddy;
	vec2 offset = vec2(eddy, fold) * 0.10;
	float side = smoothstep(0.25, 0.85, abs(face.x));
	float roof = smoothstep(0.58, 0.91, abs(face.y));
	vec3 detail = rock_face(vec2(p.x, bed) * vec2(0.067, 0.123) + offset, (1.0 - side) * (1.0 - roof))
			+ rock_face(vec2(p.z, bed) * vec2(0.067, 0.123) + offset, side * (1.0 - roof))
			+ rock_face(shelf * 0.073 + offset, roof);
	float grit = texture(erosion, (shelf + p.y * vec2(0.46, 0.25)) * 0.43).g;
	float ledge = bed * 0.325 + 0.15 * sin(bed * 0.83 + fold * 3.0) + 0.21 * detail.r;
	vec2 weather = texture(erosion, (p.xz + p.y * vec2(0.052, 0.037)) * 0.085 + fold * 0.19).rg;
	float flake = smoothstep(0.25, 0.72, weather.g * 0.54 + detail.g * 0.46);
	float delta = fwidth(ledge);
	float crack = abs(fract(ledge + 0.5) - 0.5);
	float fissure = (1.0 - smoothstep(0.008, 0.032 + delta, crack)) * (1.0 - smoothstep(0.08, 0.35, delta));
	float lip = smoothstep(0.62, 0.988, cos((ledge - 0.085) * TAU));
	float iron = 0.5 + 0.5 * sin(0.63 * bed + 5.7 * fold + 0.53 * sin(bed * 1.19 + detail.r));
	float ochre = smoothstep(0.12, 0.98, iron + 0.39 * (detail.r - 0.5));
	float varnish = smoothstep(0.50, 0.80, weather.r * 0.72 + eddy * 0.28);
	vec3 stone = mix(vec3(0.36, 0.105, 0.051), vec3(0.81, 0.321, 0.136), ochre);
	stone = mix(stone, vec3(0.17, 0.071, 0.067), varnish * 0.80);
	// Sharpen fractured strata ledges and vertical joint breaks so cliff walls read carved.
	float strata_step = abs(fract(ledge * 1.15 + 0.5) - 0.5);
	float step_shadow = (1.0 - smoothstep(0.01, 0.095 + delta * 1.2, strata_step)) * (1.0 - smoothstep(0.08, 0.36, delta));
	float vert_joint = 1.0 - smoothstep(0.0, 0.08, abs(fract((p.x + p.z * 0.6) * 0.09 + fold * 1.4) - 0.5));
	float fracture = clamp(fissure + step_shadow * 0.58 + vert_joint * 0.26 * (1.0 - roof), 0.0, 1.0);
	float caliche = smoothstep(0.67, 0.81, iron + detail.g * 0.15)
			* (1.0 - smoothstep(0.79, 0.93, iron)) * smoothstep(0.24, 0.68, fold);
	stone = mix(stone, vec3(0.97, 0.613, 0.339), 0.38 * caliche + 0.22 * lip * flake);
	stone *= max(0.10, 0.86 + 1.56 * (detail.g - 0.455) + 0.78 * (grit - 0.49) - 0.56 * fracture + 0.45 * (flake - 0.42));
	// Blend loose warm ochre sediment onto flatter ledges and slope breaks.
	float wet = 1.0 - smoothstep(-1.5, 1.65, p.y - wet_level_m + 1.6 * (detail.r - 0.38));
	float ledge_dust = smoothstep(0.50, 0.88, face.y + 0.18 * (flake - 0.5)) * (1.0 - wet);
	vec3 dust_col = mix(vec3(0.68, 0.36, 0.18), vec3(0.90, 0.60, 0.34), grit);
	stone = mix(stone, dust_col, ledge_dust * (0.28 + 0.24 * flake));
	float sunward = smoothstep(-0.38, 0.78, face.y);
	float overhang = 1.0 - smoothstep(-0.32, 0.16, face.y);
	if (travertine) {
		vec2 trickle = texture(erosion, p.zy * vec2(0.17, 0.019) + detail.rr * 0.098).rg;
		float streak = smoothstep(0.34, 0.71, trickle.r + 0.11 * (grit - 0.5));
		float moss = smoothstep(0.43, 0.79, trickle.g + 0.21 * (flake - 0.4));
		stone = mix(stone, stone * vec3(0.81, 1.14, 1.3) + vec3(0.34, 0.23, 0.10), 0.79 * streak);
		stone = mix(stone, vec3(0.096, 0.171, 0.063) * (0.56 + grit), moss * (0.91 - 0.51 * streak));
		wet = max(wet, max(0.68 * moss, 0.48 * (1.0 - streak)));
	}
	float key = smoothstep(0.08, 0.82, dot(face, vec3(-0.54, 0.66, -0.52)));
	float bounce = (1.0 - smoothstep(0.0, 9.5, p.y - wet_level_m)) * (1.0 - sunward);
	// Strong cool shelter under arches/overhangs while preserving carved strata legibility.
	vec3 shade_tint = mix(vec3(0.38, 0.44, 0.54), vec3(0.26, 0.33, 0.44), overhang);
	stone *= mix(shade_tint, vec3(1.24, 1.14, 0.99), sunward);
	stone *= (0.48 + 0.60 * COLOR.r) * (0.86 + 0.40 * key);
	float range_m = length(CAMERA_POSITION_WORLD - p);
	float dist_soft = smoothstep(125.0, 420.0, range_m) * 0.36;
	vec3 far_mist = mix(vec3(0.38, 0.47, 0.56), vec3(0.76, 0.58, 0.44), key * 0.55);
	stone = mix(stone, far_mist, dist_soft);
	ALBEDO = mix(stone, stone * vec3(0.24, 0.38, 0.50), wet);
	// Subtle cool sky-fill in shadow instead of warm self-glow so the arch underside feels sheltered.
	EMISSION = stone * (vec3(0.018, 0.036, 0.056) * (1.0 - sunward)
			+ vec3(0.26, 0.16, 0.082) * key * sunward) * (1.0 - wet) * (1.0 - dist_soft * 0.65)
			+ vec3(0.010, 0.044, 0.058) * bounce
			+ far_mist * dist_soft * 0.20;
	SPECULAR = 0.28;
	ROUGHNESS = mix(0.81 + 0.12 * detail.g, 0.38, wet);
	AO = clamp(1.0 - 0.42 * fracture - 0.22 * overhang, 0.38, 1.0);
	AO_LIGHT_AFFECT = 0.48;
	vec3 rise = dip - face * dot(dip, face);
	float bevel = sin((ledge - 0.035) * TAU) * (0.16 + 0.34 * lip);
	vec3 crease = cross(face, vec3(0.0, 1.0, 0.0)) * (detail.r - 0.5);
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * (rise * bevel + crease * 0.72));
	if (water_bounds.z > 0.0 && p.y < water_plane.z + 8.0) {
		float t = TIME * water_flow_scale;
		float lift = p.y - water_plane.z;
		float reach = reflected_reach(p) * (1.0 - smoothstep(0.0, 7.0, lift + 1.35 * (detail.r - 0.47)));
		vec2 ripple = texture(erosion, p.xz * 0.067 - t * vec2(0.013, 0.085)).rg - 0.45;
		float light = ripple_light(p, ripple, t);
		float facing = 1.0 - smoothstep(0.25, 0.91, face.y);
		EMISSION += vec3(0.038, 0.185, 0.194) * reach * (0.24 + 0.76 * facing) * (0.14 + 1.27 * light);
		ROUGHNESS = mix(ROUGHNESS, 0.24, reach * wet);
	}
}
