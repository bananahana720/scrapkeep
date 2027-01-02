#ifndef SCRAPKEEP_PBR_POM
#define SCRAPKEEP_PBR_POM

// Shared Parallax Occlusion Mapping (POM) & soft directional self-shadowing helpers.
// Strictly visual fragment-space relief: zero vertex displacement, zero collision impact.
// Every local variable is prefixed `pom_` to avoid L41 uniform shadowing across includes.
// Callers must compute `dFdx(base_uv)` / `dFdy(base_uv)` on an unmodified UV before branches (L43).

// 0 = off (low preset), 1 = medium (6..12 linear + 3 binary), 2 = high (8..24 linear + 5 binary + self-shadow).
global uniform int pom_quality;
// Global relief depth multiplier (0.0 cleanly disables POM without recompiling shaders).
global uniform float pom_depth_scale;
// World-space unit vector pointing toward the active directional sun/key light.
global uniform vec3 pom_sun_dir;
// Active camera world position (xyz) and validity flag (w > 0.5 when synced) for overloaded helper functions.
global uniform vec4 pom_cam_pos;

struct PomHit {
	vec2 uv;
	float height;
	float shadow;
	float fade;
};

float pom_grazing_fade(float pom_ndv) {
	return smoothstep(0.04, 0.22, pom_ndv);
}

float pom_distance_fade(float pom_dist_m, float pom_start_m, float pom_end_m) {
	return 1.0 - smoothstep(pom_start_m, max(pom_end_m, pom_start_m + 0.5), pom_dist_m);
}

float pom_footprint_fade(float pom_pixel_uv, float pom_start_uv, float pom_end_uv) {
	return 1.0 - smoothstep(pom_start_uv, max(pom_end_uv, pom_start_uv + 0.001), pom_pixel_uv);
}

vec3 pom_project_dir(vec3 pom_dir_w, vec3 pom_u_w, vec3 pom_v_w, vec3 pom_n_w) {
	return vec3(dot(pom_dir_w, pom_u_w), dot(pom_dir_w, pom_v_w), dot(pom_dir_w, pom_n_w));
}

int pom_linear_steps(float pom_ndv, int pom_lo_steps, int pom_hi_steps, float pom_weight) {
	int pom_tier_lo = pom_quality == 1 ? min(pom_lo_steps, 6) : pom_lo_steps;
	int pom_tier_hi = pom_quality == 1 ? min(pom_hi_steps, 12) : pom_hi_steps;
	float pom_raw = mix(float(pom_tier_hi), float(pom_tier_lo), clamp(pom_ndv, 0.0, 1.0));
	float pom_scaled = pom_raw * mix(0.55, 1.0, clamp(pom_weight, 0.0, 1.0));
	return clamp(int(round(pom_scaled)), 4, 32);
}

int pom_refine_steps(int pom_req_bin) {
	if (pom_quality <= 0) {
		return 0;
	}
	return pom_quality == 1 ? min(pom_req_bin, 3) : clamp(pom_req_bin, 1, 8);
}

// Steep linear POM + binary search refinement + soft directional self-shadowing for sampler2D (height in .a).
PomHit pom_march_2d(
		sampler2D pom_height_map,
		vec2 pom_base_uv,
		vec2 pom_uv_dx,
		vec2 pom_uv_dy,
		vec3 pom_view_ts,
		vec3 pom_light_ts,
		float pom_depth_uv,
		float pom_weight,
		int pom_lo_steps,
		int pom_hi_steps,
		int pom_req_bin,
		float pom_shadow_amt) {
	float pom_eff_w = clamp(pom_weight * pom_depth_scale, 0.0, 1.0) * pom_grazing_fade(pom_view_ts.z);
	if (pom_quality <= 0 || pom_eff_w <= 0.01 || pom_depth_uv <= 0.0001) {
		float pom_flat_h = textureGrad(pom_height_map, pom_base_uv, pom_uv_dx, pom_uv_dy).a;
		return PomHit(pom_base_uv, pom_flat_h, 1.0, 0.0);
	}

	float pom_eff_depth = pom_depth_uv * pom_eff_w;
	int pom_steps = pom_linear_steps(pom_view_ts.z, pom_lo_steps, pom_hi_steps, pom_eff_w);
	float pom_dl = 1.0 / float(pom_steps);
	vec2 pom_max_off = -(pom_view_ts.xy / max(pom_view_ts.z, 0.22)) * pom_eff_depth;
	vec2 pom_duv = pom_max_off * pom_dl;

	vec2 pom_cur_uv = pom_base_uv;
	float pom_ray_h = 1.0;
	float pom_cur_h = textureGrad(pom_height_map, pom_cur_uv, pom_uv_dx, pom_uv_dy).a;
	vec2 pom_prev_uv = pom_cur_uv;
	float pom_prev_rh = pom_ray_h;
	float pom_prev_h = pom_cur_h;
	int pom_taken = 0;

	for (int pom_i = 0; pom_i < 32; pom_i++) {
		if (pom_i >= pom_steps || pom_ray_h <= pom_cur_h) {
			break;
		}
		pom_prev_uv = pom_cur_uv;
		pom_prev_rh = pom_ray_h;
		pom_prev_h = pom_cur_h;
		pom_cur_uv += pom_duv;
		pom_ray_h -= pom_dl;
		pom_cur_h = textureGrad(pom_height_map, pom_cur_uv, pom_uv_dx, pom_uv_dy).a;
		pom_taken += 1;
	}

	vec2 pom_hit_uv = pom_cur_uv;
	float pom_hit_h = pom_cur_h;
	if (pom_taken > 0) {
		vec2 pom_lo_uv = pom_prev_uv;
		vec2 pom_hi_uv = pom_cur_uv;
		float pom_lo_rh = pom_prev_rh;
		float pom_hi_rh = pom_ray_h;
		float pom_lo_h = pom_prev_h;
		float pom_hi_h = pom_cur_h;
		int pom_bin = pom_refine_steps(pom_req_bin);
		for (int pom_b = 0; pom_b < 8; pom_b++) {
			if (pom_b >= pom_bin) {
				break;
			}
			vec2 pom_mid_uv = 0.5 * (pom_lo_uv + pom_hi_uv);
			float pom_mid_rh = 0.5 * (pom_lo_rh + pom_hi_rh);
			float pom_mid_h = textureGrad(pom_height_map, pom_mid_uv, pom_uv_dx, pom_uv_dy).a;
			if (pom_mid_rh > pom_mid_h) {
				pom_lo_uv = pom_mid_uv;
				pom_lo_rh = pom_mid_rh;
				pom_lo_h = pom_mid_h;
			} else {
				pom_hi_uv = pom_mid_uv;
				pom_hi_rh = pom_mid_rh;
				pom_hi_h = pom_mid_h;
			}
		}
		float pom_before = max(pom_lo_rh - pom_lo_h, 0.0);
		float pom_after = max(pom_hi_h - pom_hi_rh, 0.0);
		float pom_t = clamp(pom_before / max(pom_before + pom_after, 0.0001), 0.0, 1.0);
		pom_hit_uv = mix(pom_lo_uv, pom_hi_uv, pom_t);
		pom_hit_h = mix(pom_lo_h, pom_hi_h, pom_t);
	}

	float pom_shadow = 1.0;
	if (pom_quality >= 2 && pom_shadow_amt > 0.001 && pom_eff_w > 0.12 && pom_light_ts.z > 0.04 && pom_hit_h < 0.96) {
		vec2 pom_l_span = (pom_light_ts.xy / max(pom_light_ts.z, 0.25)) * pom_eff_depth * (1.0 - pom_hit_h);
		vec2 pom_sdx = pom_uv_dx * 1.45;
		vec2 pom_sdy = pom_uv_dy * 1.45;
		float pom_occ = 0.0;
		for (int pom_s = 1; pom_s <= 8; pom_s++) {
			float pom_st = float(pom_s) * 0.125;
			float pom_s_rh = pom_hit_h + (1.0 - pom_hit_h) * pom_st;
			float pom_s_h = textureGrad(pom_height_map, pom_hit_uv + pom_l_span * pom_st, pom_sdx, pom_sdy).a;
			float pom_diff = (pom_s_h - pom_s_rh) * (1.0 - pom_st * 0.62);
			pom_occ = max(pom_occ, pom_diff);
		}
		float pom_sun_vis = smoothstep(0.04, 0.22, pom_light_ts.z);
		float pom_dark = clamp(pom_occ * 3.2 * pom_shadow_amt, 0.0, 0.78) * pom_sun_vis * pom_eff_w;
		pom_shadow = 1.0 - pom_dark;
	}

	return PomHit(pom_hit_uv, pom_hit_h, pom_shadow, pom_eff_w);
}

// Steep linear POM + binary search refinement + soft directional self-shadowing for sampler2DArray (height in .a).
PomHit pom_march_array(
		sampler2DArray pom_height_arr,
		float pom_layer,
		vec2 pom_base_uv,
		vec2 pom_uv_dx,
		vec2 pom_uv_dy,
		vec3 pom_view_ts,
		vec3 pom_light_ts,
		float pom_depth_uv,
		float pom_weight,
		int pom_lo_steps,
		int pom_hi_steps,
		int pom_req_bin,
		float pom_shadow_amt) {
	float pom_eff_w = clamp(pom_weight * pom_depth_scale, 0.0, 1.0) * pom_grazing_fade(pom_view_ts.z);
	if (pom_quality <= 0 || pom_eff_w <= 0.01 || pom_depth_uv <= 0.0001) {
		float pom_flat_h = textureGrad(pom_height_arr, vec3(pom_base_uv, pom_layer), pom_uv_dx, pom_uv_dy).a;
		return PomHit(pom_base_uv, pom_flat_h, 1.0, 0.0);
	}

	float pom_eff_depth = pom_depth_uv * pom_eff_w;
	int pom_steps = pom_linear_steps(pom_view_ts.z, pom_lo_steps, pom_hi_steps, pom_eff_w);
	float pom_dl = 1.0 / float(pom_steps);
	vec2 pom_max_off = -(pom_view_ts.xy / max(pom_view_ts.z, 0.22)) * pom_eff_depth;
	vec2 pom_duv = pom_max_off * pom_dl;

	vec2 pom_cur_uv = pom_base_uv;
	float pom_ray_h = 1.0;
	float pom_cur_h = textureGrad(pom_height_arr, vec3(pom_cur_uv, pom_layer), pom_uv_dx, pom_uv_dy).a;
	vec2 pom_prev_uv = pom_cur_uv;
	float pom_prev_rh = pom_ray_h;
	float pom_prev_h = pom_cur_h;
	int pom_taken = 0;

	for (int pom_i = 0; pom_i < 24; pom_i++) {
		if (pom_i >= pom_steps || pom_ray_h <= pom_cur_h) {
			break;
		}
		pom_prev_uv = pom_cur_uv;
		pom_prev_rh = pom_ray_h;
		pom_prev_h = pom_cur_h;
		pom_cur_uv += pom_duv;
		pom_ray_h -= pom_dl;
		pom_cur_h = textureGrad(pom_height_arr, vec3(pom_cur_uv, pom_layer), pom_uv_dx, pom_uv_dy).a;
		pom_taken += 1;
	}

	vec2 pom_hit_uv = pom_cur_uv;
	float pom_hit_h = pom_cur_h;
	if (pom_taken > 0) {
		vec2 pom_lo_uv = pom_prev_uv;
		vec2 pom_hi_uv = pom_cur_uv;
		float pom_lo_rh = pom_prev_rh;
		float pom_hi_rh = pom_ray_h;
		float pom_lo_h = pom_prev_h;
		float pom_hi_h = pom_cur_h;
		int pom_bin = pom_refine_steps(pom_req_bin);
		for (int pom_b = 0; pom_b < 5; pom_b++) {
			if (pom_b >= pom_bin) {
				break;
			}
			vec2 pom_mid_uv = 0.5 * (pom_lo_uv + pom_hi_uv);
			float pom_mid_rh = 0.5 * (pom_lo_rh + pom_hi_rh);
			float pom_mid_h = textureGrad(pom_height_arr, vec3(pom_mid_uv, pom_layer), pom_uv_dx, pom_uv_dy).a;
			if (pom_mid_rh > pom_mid_h) {
				pom_lo_uv = pom_mid_uv;
				pom_lo_rh = pom_mid_rh;
				pom_lo_h = pom_mid_h;
			} else {
				pom_hi_uv = pom_mid_uv;
				pom_hi_rh = pom_mid_rh;
				pom_hi_h = pom_mid_h;
			}
		}
		float pom_before = max(pom_lo_rh - pom_lo_h, 0.0);
		float pom_after = max(pom_hi_h - pom_hi_rh, 0.0);
		float pom_t = clamp(pom_before / max(pom_before + pom_after, 0.0001), 0.0, 1.0);
		pom_hit_uv = mix(pom_lo_uv, pom_hi_uv, pom_t);
		pom_hit_h = mix(pom_lo_h, pom_hi_h, pom_t);
	}

	float pom_shadow = 1.0;
	if (pom_quality >= 2 && pom_shadow_amt > 0.001 && pom_eff_w > 0.14 && pom_light_ts.z > 0.04 && pom_hit_h < 0.96) {
		vec2 pom_l_span = (pom_light_ts.xy / max(pom_light_ts.z, 0.25)) * pom_eff_depth * (1.0 - pom_hit_h);
		vec2 pom_sdx = pom_uv_dx * 1.5;
		vec2 pom_sdy = pom_uv_dy * 1.5;
		float pom_occ = 0.0;
		for (int pom_s = 1; pom_s <= 6; pom_s++) {
			float pom_st = float(pom_s) / 6.0;
			float pom_s_rh = pom_hit_h + (1.0 - pom_hit_h) * pom_st;
			float pom_s_h = textureGrad(pom_height_arr, vec3(pom_hit_uv + pom_l_span * pom_st, pom_layer), pom_sdx, pom_sdy).a;
			float pom_diff = (pom_s_h - pom_s_rh) * (1.0 - pom_st * 0.65);
			pom_occ = max(pom_occ, pom_diff);
		}
		float pom_sun_vis = smoothstep(0.04, 0.22, pom_light_ts.z);
		float pom_dark = clamp(pom_occ * 3.0 * pom_shadow_amt, 0.0, 0.76) * pom_sun_vis * pom_eff_w;
		pom_shadow = 1.0 - pom_dark;
	}

	return PomHit(pom_hit_uv, pom_hit_h, pom_shadow, pom_eff_w);
}

// Lightweight directional horizon self-shadow for translation-offset rock scans where view ray is unavailable.
float pom_sun_shadow_array(
		sampler2DArray pom_height_arr,
		float pom_layer,
		vec2 pom_uv,
		vec2 pom_uv_dx,
		vec2 pom_uv_dy,
		float pom_base_h,
		vec3 pom_u_w,
		vec3 pom_v_w,
		vec3 pom_n_w,
		float pom_depth_uv,
		float pom_weight) {
	float pom_eff_w = clamp(pom_weight * pom_depth_scale, 0.0, 1.0);
	if (pom_quality < 2 || pom_eff_w <= 0.1 || pom_base_h >= 0.95) {
		return 1.0;
	}
	vec3 pom_l_ts = pom_project_dir(normalize(pom_sun_dir), pom_u_w, pom_v_w, pom_n_w);
	if (pom_l_ts.z <= 0.04) {
		return 1.0;
	}
	vec2 pom_l_span = (pom_l_ts.xy / max(pom_l_ts.z, 0.25)) * (pom_depth_uv * pom_eff_w) * (1.0 - pom_base_h);
	vec2 pom_sdx = pom_uv_dx * 1.5;
	vec2 pom_sdy = pom_uv_dy * 1.5;
	float pom_occ = 0.0;
	for (int pom_s = 1; pom_s <= 5; pom_s++) {
		float pom_st = float(pom_s) * 0.2;
		float pom_s_rh = pom_base_h + (1.0 - pom_base_h) * pom_st;
		float pom_s_h = textureGrad(pom_height_arr, vec3(pom_uv + pom_l_span * pom_st, pom_layer), pom_sdx, pom_sdy).a;
		pom_occ = max(pom_occ, (pom_s_h - pom_s_rh) * (1.0 - pom_st * 0.6));
	}
	float pom_sun_vis = smoothstep(0.04, 0.22, pom_l_ts.z);
	return 1.0 - clamp(pom_occ * 2.8, 0.0, 0.68) * pom_sun_vis * pom_eff_w;
}

#endif
