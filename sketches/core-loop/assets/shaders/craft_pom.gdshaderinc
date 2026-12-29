// Shared Parallax Occlusion Mapping (POM), Reoriented Normal Mapping (RNM),
// specular anti-aliasing, and physical wet clearcoat helpers for Scrapkeep PBR shaders.
// Strictly L41/L42/L43 clean: zero cell+1.0 hashing, zero dFdx/dFdy normal bending,
// zero vertex displacement, and zero extra texture taps when pom_quality <= 0.01 or dist >= 36 m.
#ifndef SCRAPKEEP_CRAFT_POM
#define SCRAPKEEP_CRAFT_POM

global uniform float pom_quality;

// Distance-adaptive steep POM with 2-step binary refinement for sampler2DArray textures
// whose alpha channel packs height in [0, 1] (world_ah, works_ah, foundry_ah, worn_ah).
// view_ts: tangent-space view vector pointing surface -> camera:
//   x = dot(view_dir, u_axis), y = dot(view_dir, v_axis), z = dot(view_dir, surf_normal).
// depth_uv: parallax height depth in UV units (depth_metres / tile_metres_xy).
// Performs ZERO texture taps when pom_quality <= 0.01 or cam_dist >= 36.0 m.
vec2 craft_pom_array(
	sampler2DArray ah_tex,
	float layer,
	vec2 uv,
	vec2 dx,
	vec2 dy,
	vec3 view_ts,
	vec2 depth_uv,
	float cam_dist
) {
	if (pom_quality <= 0.01 || cam_dist >= 36.0 || max(depth_uv.x, depth_uv.y) <= 0.0001) {
		return uv;
	}
	float pom_dist_fade = 1.0 - smoothstep(24.0, 36.0, cam_dist);
	float pom_vz = clamp(view_ts.z, 0.0, 1.0);
	float pom_graze = smoothstep(0.10, 0.42, pom_vz);
	float pom_weight = clamp(pom_quality, 0.0, 1.0) * pom_dist_fade * pom_graze;
	if (pom_weight <= 0.01) {
		return uv;
	}

	// Grazing-angle denominator clamp prevents UV swimming at shallow view angles.
	float pom_denom = max(pom_vz, 0.36);
	vec2 pom_max_offset = (view_ts.xy / pom_denom) * (depth_uv * pom_weight);
	float pom_cap = max(depth_uv.x, depth_uv.y) * 2.2;
	float pom_len = length(pom_max_offset);
	if (pom_len > pom_cap) {
		pom_max_offset *= pom_cap / pom_len;
	}

	// Adaptive step schedule: 8 linear steps in 0-18 m, tapering to 4 in 18-28 m, 3 in 28-36 m.
	int pom_steps = cam_dist < 18.0 ? 8 : (cam_dist < 28.0 ? 4 : 3);
	pom_steps = max(2, int(round(float(pom_steps) * mix(0.5, 1.0, clamp(pom_quality, 0.0, 1.0)))));
	float pom_layer_step = 1.0 / float(pom_steps);
	vec2 pom_delta_uv = pom_max_offset * pom_layer_step;

	float pom_cur_layer = 1.0;
	vec2 pom_cur_uv = uv;
	float pom_cur_h = textureGrad(ah_tex, vec3(pom_cur_uv, layer), dx, dy).a;
	if (pom_cur_h >= 0.999) {
		return uv;
	}

	vec2 pom_prev_uv = pom_cur_uv;
	float pom_prev_layer = pom_cur_layer;
	float pom_prev_h = pom_cur_h;

	for (int pom_i = 0; pom_i < 8; pom_i++) {
		if (pom_i >= pom_steps || pom_cur_h >= pom_cur_layer) {
			break;
		}
		pom_prev_uv = pom_cur_uv;
		pom_prev_layer = pom_cur_layer;
		pom_prev_h = pom_cur_h;
		pom_cur_uv -= pom_delta_uv;
		pom_cur_layer = max(pom_cur_layer - pom_layer_step, 0.0);
		pom_cur_h = textureGrad(ah_tex, vec3(pom_cur_uv, layer), dx, dy).a;
	}

	// Up to 2 binary refinement steps to sharpen brick/cobble silhouettes without staircasing.
	int pom_refine = cam_dist < 24.0 ? 2 : 1;
	vec2 pom_lo_uv = pom_prev_uv;
	vec2 pom_hi_uv = pom_cur_uv;
	float pom_lo_l = pom_prev_layer;
	float pom_hi_l = pom_cur_layer;
	float pom_lo_h = pom_prev_h;
	float pom_hi_h = pom_cur_h;

	for (int pom_b = 0; pom_b < 2; pom_b++) {
		if (pom_b >= pom_refine) {
			break;
		}
		vec2 pom_mid_uv = 0.5 * (pom_lo_uv + pom_hi_uv);
		float pom_mid_l = 0.5 * (pom_lo_l + pom_hi_l);
		float pom_mid_h = textureGrad(ah_tex, vec3(pom_mid_uv, layer), dx, dy).a;
		if (pom_mid_h >= pom_mid_l) {
			pom_hi_uv = pom_mid_uv;
			pom_hi_l = pom_mid_l;
			pom_hi_h = pom_mid_h;
		} else {
			pom_lo_uv = pom_mid_uv;
			pom_lo_l = pom_mid_l;
			pom_lo_h = pom_mid_h;
		}
	}

	float pom_before = max(pom_lo_l - pom_lo_h, 0.0);
	float pom_after = max(pom_hi_h - pom_hi_l, 0.0);
	float pom_t = clamp(pom_before / max(pom_before + pom_after, 0.0001), 0.0, 1.0);
	return mix(pom_lo_uv, pom_hi_uv, pom_t);
}

vec2 craft_pom_array(
	sampler2DArray ah_tex,
	float layer,
	vec2 uv,
	vec2 dx,
	vec2 dy,
	vec3 view_ts,
	float depth_uv,
	float cam_dist
) {
	return craft_pom_array(ah_tex, layer, uv, dx, dy, view_ts, vec2(depth_uv), cam_dist);
}

// Subtle crevice & horizon self-shadowing from the height channel so stone joints, bricks,
// and paving cobbles hold crisp tactile depth. Zero extra taps when pom_quality <= 0.01 or far.
float craft_pom_occlusion(
	sampler2DArray ah_tex,
	float layer,
	vec2 pom_uv,
	vec2 dx,
	vec2 dy,
	float surface_h,
	vec3 view_ts,
	float depth_uv,
	float cam_dist,
	float strength
) {
	float pom_base_cav = 1.0 - smoothstep(0.06, 0.48, surface_h);
	if (pom_quality <= 0.01 || cam_dist >= 28.0 || depth_uv <= 0.0001 || strength <= 0.001) {
		return clamp(1.0 - strength * 0.45 * pom_base_cav, 0.45, 1.0);
	}
	float pom_fade = (1.0 - smoothstep(18.0, 28.0, cam_dist)) * clamp(pom_quality, 0.0, 1.0);
	float pom_r = clamp(depth_uv * 0.90, 0.004, 0.08);
	vec2 pom_dir = clamp(view_ts.xy, vec2(-1.0), vec2(1.0));
	float pom_h1 = textureGrad(ah_tex, vec3(pom_uv + pom_dir * pom_r, layer), dx, dy).a;
	float pom_h2 = textureGrad(ah_tex, vec3(pom_uv + pom_dir * (pom_r * 2.0), layer), dx, dy).a;
	float pom_horizon = max(max(pom_h1 - surface_h, 0.0), max(pom_h2 - surface_h, 0.0) * 0.70);
	float pom_crevice = clamp(pom_base_cav * 0.45 + pom_horizon * 1.15 * pom_fade, 0.0, 1.0);
	return clamp(1.0 - strength * pom_crevice, 0.45, 1.0);
}

// Reoriented Normal Mapping (Barre-Brisebois & Hill): rotates detail_n into base_n's frame
// so layered normal maps preserve bevel sharpness instead of flattening under linear mix().
vec3 craft_rnm_blend(vec3 base_n, vec3 detail_n) {
	vec3 rnm_t = vec3(base_n.xy, max(base_n.z, 0.0) + 1.0);
	vec3 rnm_u = vec3(-detail_n.xy, max(detail_n.z, 0.001));
	float rnm_d = max(rnm_t.z, 0.0001);
	return normalize(rnm_t * (dot(rnm_t, rnm_u) / rnm_d) - rnm_u);
}

// Weighted RNM blend between two tangent-space normals: exact at t=0 and t=1,
// preserves matching bevel angles and avoids mid-transition normal flattening.
vec3 craft_rnm_mix(vec3 n_a, vec3 n_b, float t) {
	float rnm_w = clamp(t, 0.0, 1.0);
	if (rnm_w <= 0.001) {
		return normalize(n_a);
	}
	if (rnm_w >= 0.999) {
		return normalize(n_b);
	}
	vec3 rnm_a = normalize(vec3(n_a.xy * (1.0 - rnm_w), mix(1.0, max(n_a.z, 0.05), 1.0 - rnm_w)));
	vec3 rnm_b = normalize(vec3(n_b.xy * rnm_w, mix(1.0, max(n_b.z, 0.05), rnm_w)));
	return craft_rnm_blend(rnm_a, rnm_b);
}

// Whiteout / energy-preserving slope mix for world-space partial-derivative slopes (WorldScan.slope).
vec3 craft_whiteout_slope_mix(vec3 slope_a, vec3 slope_b, float t) {
	float rnm_w = clamp(t, 0.0, 1.0);
	vec3 rnm_lin = mix(slope_a, slope_b, rnm_w);
	float rnm_la = length(slope_a);
	float rnm_lb = length(slope_b);
	float rnm_target = mix(rnm_la, rnm_lb, rnm_w);
	float rnm_cur = length(rnm_lin);
	float rnm_mid = 4.0 * rnm_w * (1.0 - rnm_w);
	float rnm_boost = rnm_cur > 0.001
		? clamp(mix(1.0, rnm_target / rnm_cur, 0.45 * rnm_mid), 1.0, 1.35)
		: 1.0;
	return rnm_lin * rnm_boost;
}

// Projects a world-space partial-derivative slope cleanly onto base_n while clamping extreme
// bevel gradients so silhouettes never invert or go black.
vec3 craft_rnm_world_apply(vec3 base_n, vec3 world_slope, float strength) {
	vec3 rnm_n = normalize(base_n);
	vec3 rnm_tan = world_slope - rnm_n * dot(rnm_n, world_slope);
	float rnm_mag = length(rnm_tan);
	vec3 rnm_clamped = rnm_mag > 1.8 ? rnm_tan * (1.8 / rnm_mag) : rnm_tan;
	return normalize(rnm_n + rnm_clamped * strength);
}

// Kaplanyan/Hill & Toksvig geometric specular anti-aliasing: widens GGX roughness from
// screen-space normal variance dFdx(world_n)/dFdy(world_n). Modifies ROUGHNESS only (L43-safe).
float craft_specular_aa_roughness(vec3 world_n, float roughness, float variance, float threshold) {
	vec3 saa_dx = dFdx(world_n);
	vec3 saa_dy = dFdy(world_n);
	float saa_sigma2 = min(dot(saa_dx, saa_dx) + dot(saa_dy, saa_dy), 4.0);
	float saa_kernel_r2 = min(2.0 * variance * saa_sigma2, threshold);
	float saa_r = clamp(roughness, 0.04, 1.0);
	return sqrt(clamp(saa_r * saa_r + saa_kernel_r2, 0.0, 1.0));
}

float craft_specular_aa_roughness(vec3 world_n, float roughness) {
	return craft_specular_aa_roughness(world_n, roughness, 0.35, 0.18);
}

// Physical thin-film wet clearcoat for damp stone, rain-slick rock, and puddle rims.
// Returns vec2(CLEARCOAT, CLEARCOAT_ROUGHNESS). porosity: 0 = puddle/iron, 1 = porous stone/soil.
vec2 craft_wet_clearcoat(float wet_amount, float porosity) {
	float cc_w = clamp(wet_amount, 0.0, 1.0);
	float cc_film = smoothstep(0.06, 0.88, cc_w);
	float cc_pore = clamp(porosity, 0.0, 1.0);
	float cc_coat = cc_film * mix(0.92, 0.52, cc_pore);
	float cc_rough = mix(0.30, mix(0.04, 0.14, cc_pore), cc_film);
	return vec2(cc_coat, cc_rough);
}

#endif
