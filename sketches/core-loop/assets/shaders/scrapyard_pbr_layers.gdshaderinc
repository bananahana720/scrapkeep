#ifndef SCRAPKEEP_SCRAPYARD_PBR_LAYERS
#define SCRAPKEEP_SCRAPYARD_PBR_LAYERS

// Shared helpers for Scrapkeep multi-layer procedural scrapyard PBR shaders.
// Fine surface grain, stains, chipping, and slope relief come from the two
// shared tiles via surface_wear.gdshaderinc rather than per-pixel noise.

#include "res://assets/shaders/surface_wear.gdshaderinc"

vec3 scrap_triplanar_weights(vec3 world_n, float sharpness) {
	vec3 blend_w = pow(max(abs(world_n), vec3(0.0001)), vec3(max(sharpness, 1.0)));
	float sum_w = blend_w.x + blend_w.y + blend_w.z;
	return blend_w / max(sum_w, 0.0001);
}

// Thin recessed triplanar panel seam mask + analytic slope gradient (faded on curves).
vec4 scrap_panel_seams(vec3 world_pos, vec3 weights, float seam_scale) {
	float inv_s = max(seam_scale, 0.1);
	vec3 p = world_pos * inv_s;

	vec2 fx = abs(fract(p.zy) - 0.5);
	vec2 fy = abs(fract(p.xz) - 0.5);
	vec2 fz = abs(fract(p.xy) - 0.5);

	float groove_w = 0.014;
	float edge_x = smoothstep(0.5 - groove_w, 0.5 - groove_w * 0.25, max(fx.x, fx.y));
	float edge_y = smoothstep(0.5 - groove_w, 0.5 - groove_w * 0.25, max(fy.x, fy.y));
	float edge_z = smoothstep(0.5 - groove_w, 0.5 - groove_w * 0.25, max(fz.x, fz.y));

	float mask = edge_x * weights.x + edge_y * weights.y + edge_z * weights.z;

	vec2 sx_dir = sign(fract(p.zy) - 0.5);
	vec2 sy_dir = sign(fract(p.xz) - 0.5);
	vec2 sz_dir = sign(fract(p.xy) - 0.5);

	float gx_a = (fx.x > fx.y) ? sx_dir.x : 0.0;
	float gx_b = (fx.y >= fx.x) ? sx_dir.y : 0.0;
	float gy_a = (fy.x > fy.y) ? sy_dir.x : 0.0;
	float gy_b = (fy.y >= fy.x) ? sy_dir.y : 0.0;
	float gz_a = (fz.x > fz.y) ? sz_dir.x : 0.0;
	float gz_b = (fz.y >= fz.x) ? sz_dir.y : 0.0;

	vec3 grad_x = vec3(0.0, gx_b, gx_a) * (edge_x * (1.0 - edge_x) * weights.x);
	vec3 grad_y = vec3(gy_a, 0.0, gy_b) * (edge_y * (1.0 - edge_y) * weights.y);
	vec3 grad_z = vec3(gz_a, gz_b, 0.0) * (edge_z * (1.0 - edge_z) * weights.z);
	vec3 seam_grad = -(grad_x + grad_y + grad_z) * (4.0 * inv_s);
	return vec4(mask, seam_grad.x, seam_grad.y, seam_grad.z);
}

// Screen-space geometric curvature strictly from vertex varyings (safe for NORMAL perturbation).
// Returns vec2(convex_bevel_mask, concave_crevice_mask) in [0, 1].
vec2 scrap_curvature(vec3 world_n, vec3 world_pos) {
	vec3 dn_x = dFdx(world_n);
	vec3 dn_y = dFdy(world_n);
	vec3 dp_x = dFdx(world_pos);
	vec3 dp_y = dFdy(world_pos);
	float pos_step = max(length(dp_x) + length(dp_y), 0.0025);
	float norm_delta = length(dn_x) + length(dn_y);
	float bend = dot(dn_x, dp_x) + dot(dn_y, dp_y);
	float magnitude = clamp((norm_delta / pos_step) * 0.095, 0.0, 1.0);
	float convex = magnitude * smoothstep(-0.0002, 0.0012, bend);
	float concave = magnitude * smoothstep(0.0002, -0.0012, bend);
	return vec2(clamp(convex, 0.0, 1.0), clamp(concave, 0.0, 1.0));
}

// Decodes vertex COLOR channel convention:
//   r = edge-wear boost, g = cavity/crevice AO, b = salvage plate tint, a = bare metal override.
// Uncolored default white meshes (1,1,1) map to neutral (0, 0, 0.5, 0).
vec4 scrap_decode_vcolor(vec4 raw_vcol) {
	float is_default_white = step(0.995, raw_vcol.r) * step(0.995, raw_vcol.g) * step(0.995, raw_vcol.b);
	vec4 neutral = vec4(0.0, 0.0, 0.5, 0.0);
	return mix(clamp(raw_vcol, vec4(0.0), vec4(1.0)), neutral, is_default_white);
}

float scrap_luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Clamps surface albedo into a calm perceptual mid-tone band so actors and VFX pop.
vec3 scrap_compress_readability(vec3 linear_c, float min_v, float max_v, float sat_cap) {
	vec3 srgb = pow(max(linear_c, vec3(0.0001)), vec3(1.0 / 2.2));
	float lum = scrap_luma(srgb);
	float cmax = max(srgb.r, max(srgb.g, srgb.b));
	float cmin = min(srgb.r, min(srgb.g, srgb.b));
	float sat = cmax > 0.001 ? (cmax - cmin) / cmax : 0.0;
	if (sat > sat_cap) {
		srgb = mix(vec3(lum), srgb, sat_cap / max(sat, 0.0001));
	}
	float target_l = clamp(lum, min_v, max_v);
	srgb *= target_l / max(lum, 0.001);
	srgb = clamp(srgb, vec3(min_v * 0.78), vec3(max_v * 1.12));
	return pow(max(srgb, vec3(0.0)), vec3(2.2));
}

// Projects a world-space slope vector onto the surface tangent plane and converts to view-space NORMAL.
vec3 scrap_apply_world_slope_normal(vec3 world_n, vec3 world_slope, mat4 view_mat, float strength) {
	vec3 tangent_slope = world_slope - world_n * dot(world_slope, world_n);
	return normalize((view_mat * vec4(normalize(world_n + tangent_slope * strength), 0.0)).xyz);
}

#endif
