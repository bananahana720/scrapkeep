shader_type spatial;
#include "res://assets/park/spillway_reflection.gdshaderinc"
#include "res://assets/shaders/pbr_pom.gdshaderinc"

// Steel launch deck: worn and scratched plate, rusting at its sides and joints, with the remains
// of an old coat. Steep POM raymarches recessed plate lap seams, proud domed bolt heads, runner
// tread bars and hammered steel grain with soft directional self-shadowing (zero vertex change).
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world;
instance uniform float half_m = 13.0;
instance uniform float wash_m = 0.0;
// A plate that marks its take-off: how far its lip lies from its middle. Its lip is painted worn
// cream, it carries no side strips and its arrows are dull. Zero or less: the plain ramp.
instance uniform float lip_m = -1.0;
varying vec3 local_p;
varying vec3 local_n;
varying mat3 deck_rot;

void vertex() {
	local_p = VERTEX;
	local_n = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	deck_rot = mat3(
			normalize(MODEL_MATRIX[0].xyz),
			normalize(MODEL_MATRIX[1].xyz),
			normalize(MODEL_MATRIX[2].xyz));
}

float deck_band(float pom_at, float pom_hw, float pom_aa) {
	return 1.0 - smoothstep(pom_hw - pom_aa, pom_hw + pom_aa, abs(pom_at));
}

// Continuous steel-plate heightfield (0.0 deepest seam .. 1.0 proud bolt crown).
float deck_height(vec2 pom_dp, vec2 pom_dx, vec2 pom_dy, float pom_half, bool pom_side, float pom_aa) {
	vec2 pom_pitch = vec2(4.46, 4.89);
	vec2 pom_gap = (fract((pom_dp + vec2(2.23, 1.92)) / pom_pitch) - 0.5) * pom_pitch;
	float pom_seam = max(deck_band(pom_gap.x, 0.042, pom_aa), deck_band(pom_gap.y, 0.036, pom_aa));
	float pom_lip = max(deck_band(pom_gap.x + 0.068, 0.032, pom_aa), deck_band(pom_gap.y + 0.068, 0.030, pom_aa));
	float pom_bolt_d = length(abs(pom_gap) - vec2(0.21));
	float pom_bolt = smoothstep(0.088 + pom_aa, 0.022, pom_bolt_d);
	float pom_collar = (1.0 - smoothstep(0.082, 0.118 + pom_aa, pom_bolt_d)) * (1.0 - pom_bolt);
	float pom_h = 0.72 - 0.58 * pom_seam + 0.08 * pom_lip + 0.28 * sqrt(max(pom_bolt, 0.0)) - 0.12 * pom_collar;
	if (!pom_side) {
		float pom_x = abs(pom_dp.x);
		float pom_inset = min(3.34, pom_half * 0.27);
		float pom_rail = pom_x - pom_half + pom_inset;
		float pom_trk = deck_band(pom_rail, min(0.84, 0.36 * pom_inset), pom_aa * 1.4);
		float pom_bar = deck_band(fract((pom_dp.y + 0.4 * pom_x) * 0.63) - 0.5, 0.15, pom_aa * 0.8);
		float pom_tread = deck_band(fract(pom_dp.y * 3.8 + sign(pom_dp.x) * pom_dp.x * 1.9) - 0.5, 0.16, pom_aa * 2.0);
		pom_h += pom_trk * (0.09 * pom_bar + 0.05 * pom_tread);
	}
	vec3 pom_er = textureGrad(erosion, pom_dp * vec2(0.48, 0.21), pom_dx * vec2(0.48, 0.21), pom_dy * vec2(0.48, 0.21)).rgb;
	vec3 pom_gr = textureGrad(erosion, pom_dp * vec2(1.32, 0.76), pom_dx * vec2(1.32, 0.76), pom_dy * vec2(1.32, 0.76)).rgb;
	pom_h += (pom_er.g - 0.5) * 0.07 + (pom_gr.b - 0.5) * 0.05;
	return clamp(pom_h, 0.0, 1.0);
}

void fragment() {
	vec3 ln = normalize(local_n);
	// Every non-kicker dam_* user has abs(ny) >= 0.25, so only steep vertical ramp walls switch plane.
	bool is_side = abs(ln.y) < 0.25;
	bool side_x = abs(ln.x) > abs(ln.z);
	vec2 pom_base_p = is_side ? (side_x ? vec2(local_p.z, local_p.y) : vec2(local_p.x, local_p.y)) : local_p.xz;
	// Clean geometric derivatives before any branches (L43 safe).
	vec2 pom_p_dx = dFdx(pom_base_p);
	vec2 pom_p_dy = dFdy(pom_base_p);
	float pom_fp = max(max(length(pom_p_dx), length(pom_p_dy)), 0.004);
	float pom_fp_min = max(min(length(pom_p_dx), length(pom_p_dy)), 0.003);
	float pom_aa = max(0.006, 0.65 * pom_fp_min);

	// Exact analytic world-space tangent frame for the active ramp/wall plane.
	vec3 pom_ul = is_side ? (side_x ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)) : vec3(1.0, 0.0, 0.0);
	vec3 pom_vl = is_side ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
	pom_ul = normalize(pom_ul - ln * dot(ln, pom_ul));
	pom_vl = normalize(pom_vl - ln * dot(ln, pom_vl));
	vec3 pom_uw = normalize(deck_rot * pom_ul);
	vec3 pom_vw = normalize(deck_rot * pom_vl);
	vec3 pom_nw = normalize(deck_rot * ln);

	vec3 pom_view_w = normalize(CAMERA_POSITION_WORLD - world);
	vec3 pom_sun_w = normalize(pom_sun_dir);
	vec3 pom_v_ts = pom_project_dir(pom_view_w, pom_uw, pom_vw, pom_nw);
	vec3 pom_l_ts = pom_project_dir(pom_sun_w, pom_uw, pom_vw, pom_nw);

	vec2 p = pom_base_p;
	float pom_shadow = 1.0;
	float pom_fade = 0.0;
	float pom_h_hit = 0.72;

	float pom_w = (!IN_SHADOW_PASS && pom_quality > 0)
			? pom_distance_fade(length(VERTEX), 24.0, 60.0) * pom_footprint_fade(pom_fp_min, 0.025, 0.085)
			: 0.0;
	float pom_eff_w = clamp(pom_w * pom_depth_scale, 0.0, 1.0) * pom_grazing_fade(pom_v_ts.z);

	if (pom_eff_w > 0.01) {
		float pom_depth_m = 0.055 * pom_eff_w;
		int pom_steps = pom_linear_steps(pom_v_ts.z, 8, 20, pom_eff_w);
		float pom_dl = 1.0 / float(pom_steps);
		vec2 pom_max_off = -(pom_v_ts.xy / max(pom_v_ts.z, 0.22)) * pom_depth_m;
		vec2 pom_dp = pom_max_off * pom_dl;

		vec2 pom_cur_p = pom_base_p;
		float pom_ray_h = 1.0;
		float pom_cur_h = deck_height(pom_cur_p, pom_p_dx, pom_p_dy, half_m, is_side, pom_aa);
		vec2 pom_prev_p = pom_cur_p;
		float pom_prev_rh = pom_ray_h;
		float pom_prev_h = pom_cur_h;
		int pom_taken = 0;

		for (int pom_i = 0; pom_i < 24; pom_i++) {
			if (pom_i >= pom_steps || pom_ray_h <= pom_cur_h) {
				break;
			}
			pom_prev_p = pom_cur_p;
			pom_prev_rh = pom_ray_h;
			pom_prev_h = pom_cur_h;
			pom_cur_p += pom_dp;
			pom_ray_h -= pom_dl;
			pom_cur_h = deck_height(pom_cur_p, pom_p_dx, pom_p_dy, half_m, is_side, pom_aa);
			pom_taken += 1;
		}

		p = pom_cur_p;
		pom_h_hit = pom_cur_h;
		if (pom_taken > 0) {
			vec2 pom_lo_p = pom_prev_p;
			vec2 pom_hi_p = pom_cur_p;
			float pom_lo_rh = pom_prev_rh;
			float pom_hi_rh = pom_ray_h;
			float pom_lo_h = pom_prev_h;
			float pom_hi_h = pom_cur_h;
			int pom_bin = pom_refine_steps(4);
			for (int pom_b = 0; pom_b < 5; pom_b++) {
				if (pom_b >= pom_bin) {
					break;
				}
				vec2 pom_mid_p = 0.5 * (pom_lo_p + pom_hi_p);
				float pom_mid_rh = 0.5 * (pom_lo_rh + pom_hi_rh);
				float pom_mid_h = deck_height(pom_mid_p, pom_p_dx, pom_p_dy, half_m, is_side, pom_aa);
				if (pom_mid_rh > pom_mid_h) {
					pom_lo_p = pom_mid_p;
					pom_lo_rh = pom_mid_rh;
					pom_lo_h = pom_mid_h;
				} else {
					pom_hi_p = pom_mid_p;
					pom_hi_rh = pom_mid_rh;
					pom_hi_h = pom_mid_h;
				}
			}
			float pom_before = max(pom_lo_rh - pom_lo_h, 0.0);
			float pom_after = max(pom_hi_h - pom_hi_rh, 0.0);
			float pom_t = clamp(pom_before / max(pom_before + pom_after, 0.0001), 0.0, 1.0);
			p = mix(pom_lo_p, pom_hi_p, pom_t);
			pom_h_hit = mix(pom_lo_h, pom_hi_h, pom_t);
		}
		pom_fade = pom_eff_w;

		if (pom_quality >= 2 && pom_eff_w > 0.12 && pom_l_ts.z > 0.04 && pom_h_hit < 0.96) {
			vec2 pom_l_span = (pom_l_ts.xy / max(pom_l_ts.z, 0.25)) * pom_depth_m * (1.0 - pom_h_hit);
			float pom_occ = 0.0;
			for (int pom_s = 1; pom_s <= 6; pom_s++) {
				float pom_st = float(pom_s) / 6.0;
				float pom_s_rh = pom_h_hit + (1.0 - pom_h_hit) * pom_st;
				float pom_s_h = deck_height(p + pom_l_span * pom_st, pom_p_dx * 1.4, pom_p_dy * 1.4, half_m, is_side, pom_aa * 1.4);
				pom_occ = max(pom_occ, (pom_s_h - pom_s_rh) * (1.0 - pom_st * 0.62));
			}
			float pom_sun_vis = smoothstep(0.04, 0.22, pom_l_ts.z);
			pom_shadow = 1.0 - clamp(pom_occ * 2.8, 0.0, 0.74) * pom_sun_vis * pom_eff_w;
		}
	}

	float x = is_side ? abs(local_p.x) : abs(p.x);
	vec3 cast = textureGrad(erosion, p * 0.095 + 0.76, pom_p_dx * 0.095, pom_p_dy * 0.095).rgb;
	vec3 salt = textureGrad(erosion, p * vec2(0.48, 0.21) + cast.r * 0.17, pom_p_dx * vec2(0.48, 0.21), pom_p_dy * vec2(0.48, 0.21)).rgb;
	vec3 grain = textureGrad(erosion, p * vec2(1.32, 0.76), pom_p_dx * vec2(1.32, 0.76), pom_p_dy * vec2(1.32, 0.76)).rgb;
	vec2 score_scale = is_side ? vec2(0.14, 1.8) : vec2(2.3, 0.085);
	float score = textureGrad(erosion, p * score_scale + vec2(cast.r * 0.06, salt.g * 0.03), pom_p_dx * score_scale, pom_p_dy * score_scale).g;
	vec2 pitch = vec2(4.46, 4.89);
	vec2 gap = (fract((p + vec2(2.23, 1.92)) / pitch) - 0.5) * pitch;
	float seam = max(deck_band(gap.x, 0.034, pom_aa), deck_band(gap.y, 0.028, pom_aa));
	float lip = max(deck_band(gap.x + 0.061, 0.025, pom_aa), deck_band(gap.y + 0.062, 0.024, pom_aa));
	float bolts = deck_band(length(abs(gap) - vec2(0.21)), 0.069, pom_aa);
	float joint = 1.0 - smoothstep(0.05, 0.55, min(abs(gap.x), abs(gap.y)));
	float wear = smoothstep(0.33, 0.73, 0.41 * cast.r + 0.34 * salt.r + 0.25 * grain.g);
	float inset = min(3.34, half_m * 0.27);
	float rail = x - half_m + inset;
	float track = deck_band(rail, min(0.84, 0.36 * inset), pom_aa * 1.4);
	float runner = deck_band(rail - min(0.96, 0.41 * inset), 0.092, pom_aa) + deck_band(rail + min(0.93, 0.41 * inset), 0.092, pom_aa);
	float track_plate = deck_band(fract((p.y + 0.4 * x) * 0.63) - 0.5, 0.16, pom_aa * 0.8);
	float scuff = smoothstep(0.29, 0.53, 0.60 * salt.g + 0.4 * grain.b);
	vec3 steel;
	float rust;
	float scratch;
	float paint = 0.0;
	if (is_side) {
		// Vertical cheeks, ribs, and gussets: dark worn iron at the same texture scale as the top.
		float base_rust = 1.0 - smoothstep(0.0, 1.35, local_p.y);
		rust = smoothstep(0.50, 0.72, 0.55 * cast.r + 0.26 * salt.g + 0.19 * grain.r + 0.18 * base_rust + 0.08 * joint);
		scratch = smoothstep(0.68, 0.82, score) * smoothstep(0.35, 0.70, salt.r) * (1.0 - rust);
		vec3 iron = mix(vec3(0.085, 0.069, 0.056), vec3(0.230, 0.195, 0.160), wear);
		float col_lum = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
		float is_copper = smoothstep(0.06, 0.18, COLOR.r - COLOR.b) * smoothstep(0.08, 0.20, COLOR.r - COLOR.g);
		steel = mix(iron * (0.72 + 1.35 * col_lum), vec3(0.34, 0.20, 0.105), 0.72 * is_copper);
		steel = mix(steel, vec3(0.36, 0.32, 0.27), 0.65 * scratch);
		steel = mix(steel, mix(vec3(0.145, 0.056, 0.023), vec3(0.295, 0.128, 0.045), grain.g), rust);
		steel *= (1.0 - 0.62 * seam + 0.36 * lip + 0.22 * bolts * pom_fade - 0.42 * bolts * (1.0 - pom_fade));
		steel *= 0.94 + 0.58 * (grain.g - 0.43) + 0.48 * (salt.g - 0.47);
	} else {
		float arrow = smoothstep(0.20, 0.39, COLOR.r - COLOR.g) * smoothstep(0.38, 0.66, COLOR.r);
		float edge = smoothstep(0.49, 0.72, COLOR.g);
		// Water stands longest along the sides and in the joints, so rust starts there.
		float shoulder = smoothstep(0.70, 0.96, x / half_m);
		rust = smoothstep(0.52, 0.72, 0.55 * cast.r + 0.26 * salt.g + 0.19 * grain.r + 0.17 * shoulder + 0.08 * joint);
		steel = mix(vec3(0.100, 0.078, 0.060), vec3(0.270, 0.228, 0.184), wear);
		steel *= 0.68 + 0.94 * COLOR.r;
		// What is left of the old coat, flaked away where wheels and weather reached it.
		float coat = smoothstep(0.50, 0.60, 0.7 * cast.g + 0.3 * grain.r) * (1.0 - track);
		steel = mix(steel, vec3(0.240, 0.185, 0.112), 0.62 * coat);
		steel = mix(steel, vec3(0.048, 0.038, 0.030), track * 0.74);
		// Long scratches run the way things are dragged and driven up the plate.
		scratch = smoothstep(0.66, 0.80, score) * smoothstep(0.35, 0.70, salt.r) * (1.0 - rust);
		steel = mix(steel, vec3(0.40, 0.355, 0.30), 0.7 * scratch);
		steel = mix(steel, mix(vec3(0.150, 0.058, 0.024), vec3(0.310, 0.135, 0.048), grain.g), rust);
		steel *= (1.0 - 0.71 * seam + 0.45 * lip + 0.20 * bolts * pom_fade - 0.45 * bolts * (1.0 - pom_fade));
		paint = max(arrow, lip_m > 0.0 ? 0.0 : 0.65 * track * track_plate);
		steel = mix(steel, vec3(1.0, 0.43, 0.048), paint * (lip_m > 0.0 ? 0.30 + 0.45 * scuff : 0.51 + 0.49 * scuff));
		float take_off = lip_m > 0.0 ? smoothstep(lip_m - 1.35, lip_m - 1.15, p.y + 0.5 * (salt.g - 0.5)) : 0.0;
		steel = mix(steel, vec3(0.84, 0.69, 0.43), max(runner, max(edge, take_off)) * (0.62 + 0.38 * scuff));
		steel *= 0.94 + 0.62 * (grain.g - 0.43) + 0.52 * (salt.g - 0.47);
	}

	// Smooth finite-difference tangent normals from the steel heightfield (zero 2x2 quad aliasing).
	float pom_n_fade = 1.0 - smoothstep(0.025, 0.14, pom_fp);
	if (pom_n_fade > 0.02) {
		float pom_eps = max(0.012, pom_fp * 0.75);
		float pom_hx0 = deck_height(p - vec2(pom_eps, 0.0), pom_p_dx, pom_p_dy, half_m, is_side, pom_aa);
		float pom_hx1 = deck_height(p + vec2(pom_eps, 0.0), pom_p_dx, pom_p_dy, half_m, is_side, pom_aa);
		float pom_hy0 = deck_height(p - vec2(0.0, pom_eps), pom_p_dx, pom_p_dy, half_m, is_side, pom_aa);
		float pom_hy1 = deck_height(p + vec2(0.0, pom_eps), pom_p_dx, pom_p_dy, half_m, is_side, pom_aa);
		vec2 pom_grad = vec2(pom_hx1 - pom_hx0, pom_hy1 - pom_hy0) / (2.0 * pom_eps);
		float pom_relief_k = mix(0.045, 0.095, pom_fade) * pom_n_fade;
		vec3 pom_wn = normalize(pom_nw - pom_uw * (pom_grad.x * pom_relief_k) - pom_vw * (pom_grad.y * pom_relief_k));
		NORMAL = normalize((VIEW_MATRIX * vec4(pom_wn, 0.0)).xyz);
	}

	// Worn bolted steel: brushed bare ridges and bolt crowns catch crisp highlights, rust stays matte.
	float pom_bare_edge = clamp(scratch * 0.65 + bolts * 0.55 + lip * 0.35, 0.0, 1.0) * (1.0 - rust) * (1.0 - paint);
	METALLIC = clamp(0.14 + 0.34 * pom_bare_edge - 0.10 * rust - 0.06 * paint, 0.0, 0.55);
	ROUGHNESS = clamp(0.48 + 0.28 * salt.g + 0.29 * rust - 0.18 * scratch - 0.14 * bolts * (1.0 - rust), 0.22, 0.88);
	// Where the toe stands in a pool: dark wet steel, and the silt left a hand above it.
	float wet = 0.0;
	if (water_bounds.z > 0.0) {
		float reach = reflected_reach(world);
		float height = world.y - water_plane.z;
		float wet_y = is_side ? local_p.z : p.y;
		float line = wet_y + water_plane.w
				- (wash_m + 2.4 * (cast.r - 0.5) + 0.7 * (salt.g - 0.5) + 0.7 * ((is_side ? 0.0 : track) + 0.52 * seam)) * reach;
		float low = reach * (1.0 - smoothstep(-0.55, 0.45, height));
		wet = (1.0 - smoothstep(-0.15, 0.25, line)) * low;
		float silt = (1.0 - smoothstep(0.08, 0.55, abs(line - 0.42))) * low * smoothstep(0.30, 0.66, grain.g);
		steel = mix(steel, vec3(0.245, 0.170, 0.095), 0.65 * silt);
		ROUGHNESS = mix(ROUGHNESS, 0.16 + 0.12 * salt.g, wet);
		METALLIC *= 1.0 - 0.7 * wet;
	}
	float pom_cavity = clamp(0.62 + 0.38 * smoothstep(0.18, 0.76, pom_h_hit), 0.55, 1.0);
	ALBEDO = steel * (1.0 - 0.52 * wet) * mix(1.0, pom_shadow, 0.35);
	AO = clamp(pom_cavity * mix(1.0, pom_shadow, 0.75), 0.18, 1.0);
	AO_LIGHT_AFFECT = clamp(mix(0.35, 0.92, 1.0 - pom_shadow), 0.35, 0.92);
	SPECULAR = 0.5 * mix(0.30, 1.0, pom_shadow);
	// The plate lies in the shade of the cut: an even fill keeps it and its paint readable.
	EMISSION = steel * (0.30 + (lip_m > 0.0 ? 0.08 : 0.34) * paint) * (1.0 - 0.6 * wet) * mix(0.55, 1.0, pom_shadow);
}
