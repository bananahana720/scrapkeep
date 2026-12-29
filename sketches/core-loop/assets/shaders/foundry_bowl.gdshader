shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Unified PBR shader for the Brindle cast house bowl (bank, floor, rim wall).
// Uses the packed 4x3 Texture2DArray scans (foundry_ah / foundry_nr):
//  0 brick_wall_10      (dark engineering brick)
//  1 castle_brick_07    (worn red brick)
//  2 large_red_bricks   (newer patch brick)
//  3 metal_plate_02     (worn grey cast-iron plate)
//  4 metal_plate        (diamond checker plate)
//  5 rust_coarse_01     (coarse rust / cast-iron staves)
//  6 rusty_metal_04     (peeling rust boiler plate)
//  7 rusty_metal_05     (weathered foundry steel)
//  8 rusty_metal_03     (worn yellow warning paint)
//  9 metal_grate_rusty  (heavy cast-iron grate)
// 10 dark_rock_02       (cooled dark slag crust)
// 11 park_sand          (foundry sand & dust)

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/craft_pom.gdshaderinc"

uniform sampler2DArray foundry_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray foundry_nr : filter_linear_mipmap_anisotropic, repeat_enable;
// 0 = curved firebrick bank, 1 = cast-iron plate floor, 2 = riveted boiler-plate rim wall
uniform int surface_mode = 0;

const float FLOOR_R = 44.0;
const float BANK_R = 60.0;
const float BANK_H = 10.0;
const float PANEL_COUNT = 72.0;
const float RING_A_IN = 16.0;
const float RING_A_OUT = 21.0;
const float RING_B_IN = 30.0;
const float RING_B_OUT = 36.0;

varying vec3 v_local;
varying vec3 v_local_n;

float h21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 next_cell(vec2 c, vec2 d) {
	return floor(c + d + 0.5);
}

float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(h21(i), h21(next_cell(i, vec2(1.0, 0.0))), f.x),
			mix(h21(next_cell(i, vec2(0.0, 1.0))), h21(next_cell(i, vec2(1.0, 1.0))), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.53;
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 3; i++) {
		v += a * n2(p);
		p = r * p * 2.03 + vec2(13.7, 7.1);
		a *= 0.5;
	}
	return v;
}

float angle_diff(float a, float b) {
	return abs(mod(a - b + PI, TAU) - PI);
}

// Analytical arc length along the bank parabola y = BANK_H * t^2 from r = FLOOR_R.
float bank_slope_s(float r) {
	float t = clamp((r - FLOOR_R) / (BANK_R - FLOOR_R), 0.0, 1.0);
	float u = 1.25 * t;
	return 6.4 * (u * sqrt(1.0 + u * u) + log(u + sqrt(1.0 + u * u)));
}

struct SamplePBR {
	vec3 col;
	float h;
	vec3 n_ts;
	float rough;
};

SamplePBR tex_grad(float layer, vec2 uv, vec2 dx, vec2 dy) {
	vec4 ah = textureGrad(foundry_ah, vec3(uv, layer), dx, dy);
	vec4 nr = textureGrad(foundry_nr, vec3(uv, layer), dx, dy);
	vec3 n = normalize(vec3(nr.rg * 2.0 - 1.0, max(nr.b * 2.0 - 1.0, 0.1)));
	return SamplePBR(ah.rgb, ah.a, n, nr.a);
}

SamplePBR tex_grad_pom(float layer, vec2 uv, vec2 dx, vec2 dy, vec3 view_ts, vec2 depth_uv, float cam_dist, out float pom_occ) {
	vec2 shifted = craft_pom_array(foundry_ah, layer, uv, dx, dy, view_ts, depth_uv, cam_dist);
	vec4 ah = textureGrad(foundry_ah, vec3(shifted, layer), dx, dy);
	vec4 nr = textureGrad(foundry_nr, vec3(shifted, layer), dx, dy);
	pom_occ = craft_pom_occlusion(foundry_ah, layer, shifted, dx, dy, ah.a, view_ts, max(depth_uv.x, depth_uv.y), cam_dist, 0.36);
	vec3 n = normalize(vec3(nr.rg * 2.0 - 1.0, max(nr.b * 2.0 - 1.0, 0.1)));
	return SamplePBR(ah.rgb, ah.a, n, nr.a);
}

SamplePBR mix_pbr(SamplePBR a, SamplePBR b, float t) {
	float c = clamp(t, 0.0, 1.0);
	return SamplePBR(mix(a.col, b.col, c), mix(a.h, b.h, c), craft_rnm_mix(a.n_ts, b.n_ts, c), mix(a.rough, b.rough, c));
}

SamplePBR mix_height(SamplePBR a, SamplePBR b, float w) {
	float t = smoothstep(0.28, 0.72, w + (b.h - a.h) * 0.28);
	return mix_pbr(a, b, t);
}

vec3 apply_ts_normal(vec3 n_world, vec3 u_dir, vec3 v_dir, vec3 n_ts, float strength) {
	vec3 tang = normalize(u_dir - n_world * dot(u_dir, n_world));
	vec3 bita = normalize(v_dir - n_world * dot(v_dir, n_world));
	// OpenGL normal maps: +X along +U, +Y along -V (since texture V runs downward).
	return normalize(n_world * mix(1.0, max(n_ts.z, 0.25), clamp(strength, 0.0, 1.0)) + (tang * n_ts.x - bita * n_ts.y) * strength);
}

void vertex() {
	v_local = VERTEX;
	v_local_n = NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }

	vec3 p = v_local;
	vec3 dpx = dFdx(p);
	vec3 dpy = dFdy(p);
	float r = max(length(p.xz), 0.001);
	float ang = atan(p.z, p.x);
	vec2 radial_2d = p.xz / r;
	vec2 tang_2d = vec2(-radial_2d.y, radial_2d.x);
	vec3 n_world = normalize(mat3(MODEL_MATRIX) * normalize(v_local_n));
	if (!FRONT_FACING) { n_world = -n_world; }
	vec3 p_world = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - p_world;
	float cam_dist = length(to_cam);
	vec3 view_world = to_cam / max(cam_dist, 0.001);

	vec3 out_col = vec3(0.2);
	float out_rough = 0.85;
	float out_metal = 0.0;
	float out_ao = 1.0;
	float wet_film = 0.0;
	vec3 out_n = n_world;

	if (surface_mode == 0) {
		// === CURVED FIREBRICK BANK (calm ash-grey refractory brick so Brindle & orange fire both pop!) ===
		float panel_ang = TAU / PANEL_COUNT;
		float u_norm = (ang + PI) / panel_ang;
		float panel_id = floor(u_norm);
		float local_a = (fract(u_norm) - 0.5) * panel_ang;
		float arc_u = local_a * r;
		float panel_half_w = 0.5 * panel_ang * r;
		float s = bank_slope_s(r);
		float slope_total = 19.51;
		float slope_frac = clamp(s / slope_total, 0.0, 1.0);

		float dy_dr = 1.25 * clamp((r - FLOOR_R) / (BANK_R - FLOOR_R), 0.0, 1.0);
		vec3 u_vec = vec3(tang_2d.x, 0.0, tang_2d.y);
		vec3 v_vec = normalize(vec3(radial_2d.x, dy_dr, radial_2d.y));
		vec2 du = vec2(dot(dpx.xz, tang_2d), dot(dpy.xz, tang_2d));
		vec2 ds = vec2(dot(dpx, v_vec), dot(dpy, v_vec));

		float p_seed = h21(vec2(panel_id, 7.13));
		float p_seed2 = h21(vec2(panel_id, 23.41));

		vec2 b_uv0 = vec2(arc_u + p_seed * 1.8, -s - p_seed2 * 2.1) / vec2(4.2, 6.2);
		vec2 b_dx0 = vec2(du.x, -ds.x) / vec2(4.2, 6.2);
		vec2 b_dy0 = vec2(du.y, -ds.y) / vec2(4.2, 6.2);
		vec3 u_bank_w = normalize(mat3(MODEL_MATRIX) * u_vec);
		vec3 v_bank_w = normalize(mat3(MODEL_MATRIX) * (-v_vec));
		vec3 bank_view_ts = vec3(dot(view_world, u_bank_w), dot(view_world, v_bank_w), dot(view_world, n_world));
		float brick_occ = 1.0;
		SamplePBR eng_brick = tex_grad_pom(0.0, b_uv0, b_dx0, b_dy0, bank_view_ts, vec2(0.055) / vec2(4.2, 6.2), cam_dist, brick_occ);
		// Shift brick to calmer, lighter ash-grey refractory tone (zero heavy red-brown!).
		float e_lum = dot(eng_brick.col, vec3(0.299, 0.587, 0.114));
		eng_brick.col = mix(vec3(e_lum), eng_brick.col, 0.16) * vec3(1.55, 1.50, 1.44);

		float macro = fbm(vec2(ang * 14.0, s * 0.22));
		float panel_var = (p_seed - 0.5) * 0.22;
		float red_share = smoothstep(0.32, 0.78, macro + 0.20 * smoothstep(0.22, 0.60, slope_frac) + panel_var) * 0.68;
		SamplePBR brick = eng_brick;
		if (red_share > 0.02) {
			vec2 b_uv1 = vec2(arc_u + p_seed2 * 2.4, -s + p_seed * 1.6) / vec2(4.6, 5.8);
			vec2 b_dx1 = vec2(du.x, -ds.x) / vec2(4.6, 5.8);
			vec2 b_dy1 = vec2(du.y, -ds.y) / vec2(4.6, 5.8);
			float red_occ = 1.0;
			SamplePBR red_brick = tex_grad_pom(1.0, b_uv1, b_dx1, b_dy1, bank_view_ts, vec2(0.055) / vec2(4.6, 5.8), cam_dist, red_occ);
			float red_lum = dot(red_brick.col, vec3(0.299, 0.587, 0.114));
			red_brick.col = mix(vec3(red_lum), red_brick.col, 0.14) * vec3(1.12, 1.08, 1.04);
			brick = mix_height(eng_brick, red_brick, red_share);
			brick_occ = mix(brick_occ, red_occ, red_share);
		}
		out_ao *= brick_occ;

		// Patches of newer repair firebrick (also calm ash-dusted buff-grey).
		float patch_cell = floor(s / 3.6);
		float patch_pick = h21(vec2(panel_id, patch_cell + 41.0));
		float in_patch = step(0.84, patch_pick) * smoothstep(0.18, 0.24, slope_frac) * (1.0 - smoothstep(0.82, 0.88, slope_frac));
		if (in_patch > 0.01) {
			vec2 p_uv = vec2(arc_u + p_seed * 1.2, -s) / vec2(3.6, 3.6);
			vec2 p_dx = vec2(du.x, -ds.x) / vec2(3.6, 3.6);
			vec2 p_dy = vec2(du.y, -ds.y) / vec2(3.6, 3.6);
			SamplePBR repair = tex_grad(2.0, p_uv, p_dx, p_dy);
			float rep_lum = dot(repair.col, vec3(0.299, 0.587, 0.114));
			repair.col = mix(vec3(rep_lum), repair.col, 0.14) * vec3(1.02, 0.99, 0.95);
			float edge = 1.0 - smoothstep(0.45, 0.49, abs(fract(s / 3.6) - 0.5));
			brick = mix_pbr(brick, repair, in_patch * 0.85 * edge);
		}

		// Per-panel subtle age shift + grey-white kiln ash film so Brindle's dark green hull reads clearly!
		brick.col *= 0.88 + 0.22 * p_seed2;
		float ash_film = smoothstep(0.22, 0.82, slope_frac) * (0.42 + 0.30 * macro);
		brick.col = mix(brick.col, vec3(0.32, 0.31, 0.30), ash_film * 0.58);

		// Sparse brick-shaped missing bricks (2-6 bricks wide x 1-2 courses, sharp edges, dark backing; <= ~12 spots total).
		float b_row = floor(s / 0.22);
		float b_col_w = 0.52;
		float b_col = floor((arc_u + mod(b_row, 2.0) * 0.5 * b_col_w) / b_col_w);
		float pocket_id = floor(panel_id / 6.0);
		float pocket_pick = h21(vec2(pocket_id, 53.7));
		float pocket_on = step(0.18, pocket_pick) * step(pocket_pick, 0.96);
		float pocket_p = floor(pocket_id * 6.0 + h21(vec2(pocket_id, 11.1)) * 5.0);
		float pocket_row = floor(22.0 + h21(vec2(pocket_id, 29.3)) * 40.0);
		float pocket_w = 2.0 + floor(h21(vec2(pocket_id, 37.9)) * 4.0);
		float pocket_h = 1.0 + step(0.55, h21(vec2(pocket_id, 61.2)));
		float in_miss = pocket_on
				* step(abs(panel_id - pocket_p), 0.1)
				* step(abs(b_col), pocket_w * 0.5)
				* step(0.0, b_row - pocket_row) * step(b_row - pocket_row, pocket_h - 0.1);
		if (in_miss > 0.5) {
			brick.col = vec3(0.032, 0.030, 0.029);
			brick.rough = 0.96;
			brick.n_ts = vec3(0.0, 0.0, 1.0);
			out_ao *= 0.35;
		}

		// Flush cast-iron joints between every 5-degree panel + horizontal expansion bands.
		float dist_v = panel_half_w - abs(arc_u);
		float v_joint = 1.0 - smoothstep(0.025, 0.075, dist_v);
		float v_bevel = smoothstep(0.025, 0.08, dist_v) * (1.0 - smoothstep(0.08, 0.14, dist_v));
		float dist_h = abs(fract(s / 4.85 + 0.5) - 0.5) * 4.85;
		float h_joint = (1.0 - smoothstep(0.022, 0.065, dist_h)) * step(0.12, s) * step(s, slope_total - 0.2);

		// Burnt black & vitrified slag glaze at the foot of the bank.
		float burn_noise = n2(vec2(ang * 18.0, s * 0.65)) * 0.65 + n2(vec2(ang * 36.0 + 4.2, s * 1.3)) * 0.35;
		float foot_burn = 1.0 - smoothstep(0.0, 0.28 + 0.14 * burn_noise, slope_frac);
		float foot_glaze = (1.0 - smoothstep(0.0, 0.14 + 0.08 * burn_noise, slope_frac)) * smoothstep(0.32, 0.68, burn_noise);

		// Soot fans rising behind the four quench vents (60, 120, 240, 300 deg).
		float vent_d = min(min(angle_diff(ang, radians(60.0)), angle_diff(ang, radians(120.0))),
				min(angle_diff(ang, radians(240.0)), angle_diff(ang, radians(300.0))));
		float fan_w = 0.075 + 0.16 * slope_frac;
		float soot_fan = (1.0 - smoothstep(fan_w * 0.22, fan_w, vent_d + (burn_noise - 0.5) * 0.032))
				* (1.0 - smoothstep(0.28, 0.92, slope_frac));

		// Dusty foundry sand settling near the top edge of the bank.
		float top_dust = smoothstep(0.70, 0.99, slope_frac + (burn_noise - 0.5) * 0.18);

		out_col = brick.col;
		out_rough = brick.rough;
		vec3 n_ts = brick.n_ts;

		// Blend top dust softly into brick joints first (height-biased, fetch only where needed).
		if (top_dust > 0.01) {
			vec4 sand_ah = textureGrad(foundry_ah, vec3(vec2(arc_u, -s) / 3.5, 11.0), vec2(du.x, -ds.x) / 3.5, vec2(du.y, -ds.y) / 3.5);
			float sand_l = dot(sand_ah.rgb, vec3(0.299, 0.587, 0.114));
			vec3 sand_col = mix(vec3(sand_l), sand_ah.rgb, 0.25) * vec3(0.44, 0.40, 0.36);
			float dust_amt = top_dust * smoothstep(0.15, 0.85, 1.0 - brick.h * 0.55) * 0.52;
			out_col = mix(out_col, sand_col, dust_amt);
			out_rough = mix(out_rough, 0.94, dust_amt);
		}

		// Foot burn & glassy slag glaze.
		out_col *= mix(1.0, 0.26, foot_burn * 0.88);
		out_col = mix(out_col, vec3(0.028, 0.027, 0.034), foot_glaze * 0.78);
		out_rough = mix(out_rough, 0.24, foot_glaze * 0.78);

		// Soot fans over quench vents.
		out_col *= mix(1.0, 0.20, soot_fan * 0.88);
		out_rough = mix(out_rough, 0.95, soot_fan * 0.72);

		// Flush cast-iron panel joints (frozen slag is now real 3D crust geometry below two spouts).
		float joint = max(v_joint, h_joint);
		out_col = mix(out_col, vec3(0.042, 0.040, 0.039), joint * 0.94);
		out_col *= 1.0 - 0.30 * v_bevel;
		out_rough = mix(out_rough, 0.46, joint);
		out_metal = mix(out_metal, 0.72, joint);
		out_ao *= mix(1.0, 0.42, v_joint * 0.70 + h_joint * 0.48);

		// Subtle grounding crease where bank meets floor.
		out_ao *= mix(0.54, 1.0, smoothstep(0.0, 1.4, s));

		out_n = apply_ts_normal(n_world, u_vec, v_vec, n_ts, mix(0.95, 0.25, joint));

	} else if (surface_mode == 1) {
		// === CAST-IRON PLATE FLOOR (neutral grey plates, sand joints, worn play rings, slag runners) ===
		vec2 p_xz = p.xz;
		vec2 dx_xz = dpx.xz;
		vec2 dy_xz = dpy.xz;

		// Cast-iron plate grid (2.4 x 2.4 m plates, slightly staggered rows).
		float plate_sz = 2.4;
		float row_idx = floor(p_xz.y / plate_sz);
		float stagger = mod(row_idx, 2.0) * 0.5 * plate_sz;
		vec2 grid_p = vec2(p_xz.x + stagger, p_xz.y) / plate_sz;
		vec2 cell_id = floor(grid_p);
		vec2 cell_f = fract(grid_p);
		vec2 dist_edge = min(cell_f, 1.0 - cell_f) * plate_sz;
		float joint_d = min(dist_edge.x, dist_edge.y);
		float plate_joint = 1.0 - smoothstep(0.025, 0.075, joint_d);
		float plate_bevel = smoothstep(0.025, 0.075, joint_d) * (1.0 - smoothstep(0.075, 0.13, joint_d));

		float p_rnd = h21(cell_id + vec2(3.7, 11.9));
		float p_rnd2 = h21(cell_id + vec2(17.3, 5.1));
		vec2 plate_uv = (p_xz + vec2(p_rnd, p_rnd2) * 2.5) / 3.6;
		vec3 u_floor_w = normalize(mat3(MODEL_MATRIX) * vec3(1.0, 0.0, 0.0));
		vec3 v_floor_w = normalize(mat3(MODEL_MATRIX) * vec3(0.0, 0.0, 1.0));
		vec3 floor_view_ts = vec3(dot(view_world, u_floor_w), dot(view_world, v_floor_w), dot(view_world, n_world));
		float plate_occ = 1.0;
		SamplePBR iron = tex_grad_pom(3.0, plate_uv, dx_xz / 3.6, dy_xz / 3.6, floor_view_ts, vec2(0.032 / 3.6), cam_dist, plate_occ);
		// Desaturate strictly to neutral cool-grey cast iron (ZERO olive, ZERO orange/red!).
		float iron_lum = dot(iron.col, vec3(0.299, 0.587, 0.114));
		iron.col = mix(vec3(iron_lum), iron.col, 0.05) * vec3(1.82, 1.87, 1.92) * (0.80 + 0.32 * p_rnd);

		// Macro oil/scorch/drag-wear variation across the floor.
		float wear = fbm(p_xz * 0.11 + vec2(2.1, 4.7));
		float drag = n2(vec2(ang * 24.0, r * 0.45));
		float polish = smoothstep(0.45, 0.82, wear * 0.6 + drag * 0.4);
		iron.col *= mix(0.86, 1.16, polish);
		iron.rough = mix(clamp(iron.rough * 0.92, 0.48, 0.82), 0.34, polish * 0.68);
		float iron_metal = mix(0.42, 0.68, polish * 0.55);

		// Cool pale ash-grey casting sand in joints (strictly grey, no orange!; fetch only in joints/edge).
		float edge_sand = smoothstep(40.2, 43.8, r + (wear - 0.5) * 1.4) * (0.45 + 0.45 * wear);
		float sand_mask = max(plate_joint, edge_sand * 0.58);

		out_col = iron.col;
		out_rough = iron.rough;
		out_metal = iron_metal;
		out_ao *= mix(plate_occ, 1.0, sand_mask * 0.70);
		vec3 n_ts = iron.n_ts;

		// Blend foundry sand cleanly into joints & foot edges.
		if (sand_mask > 0.01) {
			SamplePBR sand = tex_grad(11.0, p_xz / 3.2, dx_xz / 3.2, dy_xz / 3.2);
			float s_lum = dot(sand.col, vec3(0.299, 0.587, 0.114));
			sand.col = vec3(s_lum) * vec3(0.36, 0.37, 0.38);
			out_col = mix(out_col, sand.col, sand_mask * 0.85);
			out_rough = mix(out_rough, 0.95, sand_mask);
			out_metal = mix(out_metal, 0.0, sand_mask);
			n_ts = craft_rnm_mix(n_ts, sand.n_ts, sand_mask * 0.65);
		}
		out_ao *= mix(1.0, 0.50, plate_joint * 0.82);
		out_col *= 1.0 - 0.22 * plate_bevel;

		// Two readable play rings (16-21 m, 30-36 m): worn, slightly brighter steel tracks.
		float in_ring_a = smoothstep(RING_A_IN - 0.35, RING_A_IN + 0.35, r) * (1.0 - smoothstep(RING_A_OUT - 0.35, RING_A_OUT + 0.35, r));
		float in_ring_b = smoothstep(RING_B_IN - 0.35, RING_B_IN + 0.35, r) * (1.0 - smoothstep(RING_B_OUT - 0.35, RING_B_OUT + 0.35, r));
		float ring_track = max(in_ring_a, in_ring_b);
		float ring_curb = max(
				max(1.0 - smoothstep(0.08, 0.24, abs(r - RING_A_IN)), 1.0 - smoothstep(0.08, 0.24, abs(r - RING_A_OUT))),
				max(1.0 - smoothstep(0.08, 0.24, abs(r - RING_B_IN)), 1.0 - smoothstep(0.08, 0.24, abs(r - RING_B_OUT))));
		// Brushed brighter steel track so combat lanes stand out crisply without olive tint.
		vec3 track_col = mix(vec3(iron_lum), iron.col, 0.14) * vec3(1.12, 1.11, 1.09);
		out_col = mix(out_col, track_col, ring_track * 0.68 * (1.0 - plate_joint * 0.72));
		out_rough = mix(out_rough, 0.32, ring_track * 0.60 * (1.0 - plate_joint));
		out_metal = mix(out_metal, 0.74, ring_track * 0.50 * (1.0 - plate_joint));
		// Dark worn channel lip flanking each play ring.
		out_col = mix(out_col, vec3(0.045, 0.044, 0.043), ring_curb * 0.82);
		out_ao *= mix(1.0, 0.62, ring_curb * 0.75);

		// Flush frozen slag runners leading from furnace side (140, 50, 345) & pour spouts (15, 165, 255).
		float d_furn = min(angle_diff(ang, radians(140.0)), min(angle_diff(ang, radians(50.0)), angle_diff(ang, radians(345.0))));
		float d_spout = min(angle_diff(ang, radians(15.0)), min(angle_diff(ang, radians(165.0)), angle_diff(ang, radians(255.0))));
		float run_perp = min(d_furn, d_spout) * r;
		float runner_mask = (1.0 - smoothstep(0.42, 0.56, run_perp)) * smoothstep(8.5, 11.5, r) * (1.0 - smoothstep(43.2, 44.0, r));
		float runner_lip = smoothstep(0.48, 0.60, run_perp) * (1.0 - smoothstep(0.60, 0.80, run_perp)) * smoothstep(8.5, 11.5, r);
		if (runner_mask > 0.01) {
			SamplePBR slag = tex_grad(10.0, p_xz / 2.6, dx_xz / 2.6, dy_xz / 2.6);
			slag.col *= vec3(0.24, 0.22, 0.23);
			out_col = mix(out_col, slag.col, runner_mask * 0.90);
			out_rough = mix(out_rough, clamp(slag.rough * 0.36, 0.14, 0.28), runner_mask * 0.92);
			out_metal = mix(out_metal, 0.20, runner_mask);
			out_ao *= mix(1.0, 0.62, runner_mask * 0.55);
			n_ts = craft_rnm_mix(n_ts, slag.n_ts, runner_mask * 0.8);
		}
		out_col = mix(out_col, vec3(0.08, 0.075, 0.072), runner_lip * 0.72);

		// Wet dark glossy streaks draining onto the floor in front of the 4 quench vents (60, 120, 240, 300 deg).
		float v_ang = min(min(angle_diff(ang, radians(60.0)), angle_diff(ang, radians(120.0))),
				min(angle_diff(ang, radians(240.0)), angle_diff(ang, radians(300.0))));
		float wet_w = 0.045 + 0.025 * (1.0 - smoothstep(36.0, 44.0, r));
		float wet_streak = (1.0 - smoothstep(wet_w * 0.45, wet_w, v_ang + (wear - 0.5) * 0.018))
				* smoothstep(35.0, 38.0, r) * (1.0 - smoothstep(43.2, 44.0, r));
		if (wet_streak > 0.01) {
			out_col *= mix(1.0, 0.44, wet_streak * 0.85);
			out_rough = mix(out_rough, 0.14, wet_streak * 0.90);
			out_metal = mix(out_metal, 0.22, wet_streak * 0.5);
			wet_film = wet_streak;
		}

		// Grounding AO right around the bank foot crease and crane mast bases (45,135,225,315 @ r=27).
		out_ao *= mix(1.0, 0.52, smoothstep(41.8, 44.0, r));
		float mast_d = min(min(angle_diff(ang, radians(45.0)), angle_diff(ang, radians(135.0))),
				min(angle_diff(ang, radians(225.0)), angle_diff(ang, radians(315.0)))) * 27.0;
		float mast_r = abs(r - 27.0);
		float mast_ao = 1.0 - smoothstep(1.2, 3.6, length(vec2(mast_d, mast_r)));
		out_ao *= mix(1.0, 0.48, mast_ao);

		out_n = apply_ts_normal(n_world, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), n_ts, 0.85);

	} else if (surface_mode == 2) {
		// === RIVETED BOILER-PLATE RIM WALL (1.2 x 2.4 m lapped plates, dark red-brown soot rust — NO orange!) ===
		float arc_len = ang * BANK_R;
		float h_y = p.y - BANK_H;
		vec3 u_vec = vec3(tang_2d.x, 0.0, tang_2d.y);
		vec3 v_vec = vec3(0.0, 1.0, 0.0);
		vec2 du = vec2(dot(dpx.xz, tang_2d), dot(dpy.xz, tang_2d));
		vec2 dy = vec2(dpx.y, dpy.y);

		// Staggered 2.4 m wide x 1.2 m tall boiler plates with lapped seams.
		float row_i = floor(h_y / 1.2);
		float u_shift = arc_len + mod(row_i, 2.0) * 1.2;
		vec2 p_cell = vec2(floor(u_shift / 2.4), row_i);
		vec2 p_f = vec2(fract(u_shift / 2.4), fract(h_y / 1.2));
		float p_seed = h21(p_cell + vec2(9.2, 4.4));

		// Missing upper plates use pure angle cell so inner (r=60) and outer (r=62) faces align for true daylight holes.
		float ang_cell = floor((ang + PI) / (TAU / 150.0));
		float miss_seed = h21(vec2(ang_cell, row_i + 17.3));
		float ang_f = fract((ang + PI) / (TAU / 150.0));
		float missing = step(0.92, miss_seed) * step(2.4, h_y) * step(h_y, 5.75) * step(0.10, ang_f) * step(ang_f, 0.90) * step(0.10, p_f.y) * step(p_f.y, 0.90);
		if (!IN_SHADOW_PASS && missing > 0.5) { discard; }

		float plate_layer = (p_seed >= 0.42) ? 7.0 : 6.0;
		vec2 p_uv = (p_seed >= 0.42) ? vec2(arc_len + 1.1, -h_y) / 2.4 : vec2(arc_len, -h_y) / 2.4;
		vec2 p_dx = vec2(du.x, -dy.x) / 2.4;
		vec2 p_dy = vec2(du.y, -dy.y) / 2.4;
		vec3 u_rim_w = normalize(mat3(MODEL_MATRIX) * u_vec);
		vec3 v_rim_w = normalize(mat3(MODEL_MATRIX) * (-v_vec));
		vec3 rim_view_ts = vec3(dot(view_world, u_rim_w), dot(view_world, v_rim_w), dot(view_world, n_world));
		float rim_occ = 1.0;
		SamplePBR plate = tex_grad_pom(plate_layer, p_uv, p_dx, p_dy, rim_view_ts, vec2(0.024 / 2.4), cam_dist, rim_occ);
		// Rust toward red-brown soot iron (orange belongs strictly to Brindle's attacks!), pale enough
		// that plates and columns still read from the ball's height in the rim's own shade.
		float p_lum = dot(plate.col, vec3(0.299, 0.587, 0.114));
		plate.col = mix(vec3(p_lum), plate.col, 0.34) * vec3(3.00, 2.28, 2.10) * (0.72 + 0.34 * p_seed);

		// Lapped seams + crisp rivet rows along horizontal & vertical plate edges.
		float seam_x = 1.0 - smoothstep(0.014, 0.042, min(p_f.x, 1.0 - p_f.x) * 2.4);
		float seam_y = 1.0 - smoothstep(0.014, 0.042, min(p_f.y, 1.0 - p_f.y) * 1.2);
		float lap_step = smoothstep(0.02, 0.12, p_f.y);
		float rivet_u = step(abs(p_f.y - 0.08), 0.036) + step(abs(p_f.y - 0.92), 0.036);
		float rivet_dot_h = 1.0 - smoothstep(0.018, 0.036, length(vec2((fract(u_shift * 5.0) - 0.5) * 0.2, (p_f.y < 0.5 ? p_f.y - 0.08 : p_f.y - 0.92) * 1.2)));
		float rivet_v = step(abs(p_f.x - 0.032), 0.024) + step(abs(p_f.x - 0.968), 0.024);
		float rivet_dot_v = 1.0 - smoothstep(0.018, 0.036, length(vec2((p_f.x < 0.5 ? p_f.x - 0.032 : p_f.x - 0.968) * 2.4, (fract(h_y * 5.0) - 0.5) * 0.2)));
		float rivets = clamp(rivet_u * rivet_dot_h + rivet_v * rivet_dot_v, 0.0, 1.0);

		float streak = fbm(vec2(arc_len * 2.8, h_y * 0.35)) * (1.0 - p_f.y);
		out_col = plate.col * (1.0 - 0.38 * max(seam_x, seam_y)) * mix(0.84, 1.0, lap_step) * mix(1.0, 0.72, streak * 0.65);
		out_col = mix(out_col, vec3(0.09, 0.075, 0.072), rivets * 0.68);
		out_rough = clamp(plate.rough, 0.44, 0.90);
		out_metal = mix(0.38, 0.68, smoothstep(0.75, 0.35, plate.rough));
		out_ao *= mix(1.0, 0.45, max(seam_x, seam_y) * 0.8) * rim_occ;
		out_n = apply_ts_normal(n_world, u_vec, v_vec, plate.n_ts, 0.42);

	} else if (surface_mode == 3) {
		// === OPEN-SIDE SKIP RAMP (light worn steel deck readable from 60 m; see-through trestle sides!) ===
		float is_top = smoothstep(0.55, 0.80, abs(n_world.y));
		// Side cheeks: discard interior except crisp steel truss chords, vertical posts & X-braces so players see behind ramps!
		if (is_top < 0.5 && !IN_SHADOW_PASS) {
			float ramp_x = abs(p.x);
			float bay_u = fract(ramp_x / 3.2);
			float rel_y = p.y / max(0.35, (41.0 - ramp_x) * (6.5 / 16.0));
			float chord = step(rel_y, 0.16) + step(0.82, rel_y);
			float post = step(bay_u, 0.11) + step(0.89, bay_u);
			float diag = 1.0 - smoothstep(0.068, 0.105, abs(bay_u - rel_y)) * smoothstep(0.068, 0.105, abs(1.0 - bay_u - rel_y));
			if (max(chord, max(post, diag)) < 0.5) { discard; }
		}
		vec2 r_uv = (is_top > 0.5) ? p.xz / 1.4 : vec2(p.x + p.z, -p.y) / 1.6;
		vec2 r_dx = (is_top > 0.5) ? dpx.xz / 1.4 : vec2(dpx.x + dpx.z, -dpx.y) / 1.6;
		vec2 r_dy = (is_top > 0.5) ? dpy.xz / 1.4 : vec2(dpy.x + dpy.z, -dpy.y) / 1.6;
		SamplePBR chk = tex_grad(4.0, r_uv, r_dx, r_dy);
		float c_lum = dot(chk.col, vec3(0.299, 0.587, 0.114));
		// High-value cool worn steel deck (ZERO brown, ZERO orange — reads cleanly against the wall from 60 m!).
		chk.col = vec3(c_lum) * vec3(1.62, 1.66, 1.72);

		float dist_axis = abs(p.z);
		float wear_line = is_top * (1.0 - smoothstep(1.2, 2.9, dist_axis));
		float lip_band = is_top * smoothstep(4.9, 5.5, p.y);
		float cheek_edge = is_top * smoothstep(3.45, 3.85, dist_axis);

		out_col = (is_top > 0.5) ? mix(chk.col * 0.78, chk.col * 1.28, wear_line * 0.80) : vec3(0.14, 0.15, 0.16);
		out_col = mix(out_col, vec3(0.72, 0.74, 0.76), lip_band * 0.65);
		out_col = mix(out_col, vec3(0.10, 0.11, 0.12), cheek_edge * 0.88);
		out_rough = mix(clamp(chk.rough * 0.78, 0.30, 0.64), 0.20, wear_line * 0.75);
		out_metal = mix(0.68, 0.88, wear_line * 0.65);
		out_ao = 1.0 - 0.14 * (1.0 - chk.h);
		out_n = apply_ts_normal(n_world, (is_top > 0.5) ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0),
				(is_top > 0.5) ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0), chk.n_ts, mix(0.75, 0.38, wear_line));

	} else if (surface_mode == 4) {
		// === FAR FOUNDRY GROUND & SLAG-CINDER SKIRT (replaces striped sandstone strip) ===
		vec2 f_xz = p.xz;
		vec2 dx_f = dpx.xz;
		vec2 dy_f = dpy.xz;
		float macro = fbm(f_xz * 0.025 + vec2(3.1, 7.7));
		float med = fbm(f_xz * 0.09 - vec2(1.9, 4.3));
		SamplePBR cinder = tex_grad(10.0, f_xz / 14.0, dx_f / 14.0, dy_f / 14.0);
		SamplePBR grit = tex_grad(11.0, f_xz / 22.0 + vec2(0.37, 0.61), dx_f / 22.0, dy_f / 22.0);
		SamplePBR grit2 = tex_grad(11.0, f_xz.yx / 53.0 - vec2(0.21, 0.44), dy_f.yx / 53.0, dx_f.yx / 53.0);
		float s_l = dot(grit.col, vec3(0.299, 0.587, 0.114));
		vec3 dust_col = mix(vec3(s_l), mix(grit.col, grit2.col, 0.45), 0.35) * vec3(0.42, 0.36, 0.31);
		vec3 slag_col = cinder.col * vec3(0.30, 0.27, 0.26);
		float yard_share = 1.0 - smoothstep(78.0, 175.0, r + (macro - 0.5) * 45.0);
		out_col = mix(dust_col, slag_col, clamp(yard_share * 0.85 + (1.0 - med) * 0.18, 0.0, 1.0));
		out_col *= 0.82 + 0.34 * macro;
		out_rough = mix(0.95, 0.84, yard_share * 0.5);
		out_metal = 0.0;
		out_ao = 1.0;
		out_n = apply_ts_normal(n_world, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), craft_rnm_mix(grit.n_ts, cinder.n_ts, yard_share * 0.6), 0.55);
	}

	ALBEDO = out_col;
	ROUGHNESS = clamp(craft_specular_aa_roughness(out_n, out_rough, 0.35, 0.18), 0.14, 0.98);
	vec2 wet_cc = craft_wet_clearcoat(wet_film, 0.25);
	CLEARCOAT = wet_cc.x;
	CLEARCOAT_ROUGHNESS = wet_cc.y;
	METALLIC = clamp(out_metal, 0.0, 0.95);
	AO = clamp(out_ao, 0.25, 1.0);
	AO_LIGHT_AFFECT = 0.55;
	NORMAL = normalize(mat3(VIEW_MATRIX) * out_n);
}
