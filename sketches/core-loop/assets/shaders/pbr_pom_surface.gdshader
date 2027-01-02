shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Reusable hyperrealistic PBR + Parallax Occlusion Mapping surface shader.
// Channel packing:
//   albedo_tex : RGB sRGB weathered albedo (no baked hard shadows)
//   normal_tex : RGB OpenGL tangent-space normal (+X right, +Y up / -V, +Z out)
//   ormh_tex   : RGBA linear (R = cavity AO, G = roughness, B = metallic, A = height 0..1)
// Visual-only fragment relief: zero vertex displacement, zero collision change.

#include "res://assets/shaders/pbr_pom.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"

group_uniforms maps;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ormh_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;

group_uniforms projection;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform bool use_vertex_color = false;
uniform bool triplanar_mode = false;
uniform bool triplanar_world_space = true;
uniform float tile_metres : hint_range(0.25, 24.0) = 2.0;
uniform float uv_scale : hint_range(0.1, 16.0) = 1.0;

group_uniforms parallax;
uniform float pom_depth : hint_range(0.0, 0.12) = 0.045;
uniform int pom_min_steps : hint_range(4, 24) = 8;
uniform int pom_max_steps : hint_range(8, 48) = 24;
uniform int pom_binary_steps : hint_range(1, 8) = 5;
uniform float pom_fade_start : hint_range(1.0, 80.0) = 18.0;
uniform float pom_fade_end : hint_range(4.0, 140.0) = 44.0;
uniform float pom_self_shadow : hint_range(0.0, 1.0) = 0.72;

group_uniforms surface;
uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.85;
uniform float roughness_scale : hint_range(0.1, 2.0) = 1.0;
uniform float metallic_scale : hint_range(0.0, 2.0) = 1.0;
uniform float specular_strength : hint_range(0.0, 1.0) = 0.5;
uniform float top_dust_strength : hint_range(0.0, 0.6) = 0.12;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec3 v_local_pos;
varying vec3 v_local_normal;
varying mat3 v_model_rot;

struct PomPlaneSample {
	vec3 albedo;
	vec3 normal_space;
	vec4 ormh;
	float shadow;
};

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_local_pos = VERTEX;
	v_local_normal = normalize(NORMAL);
	v_model_rot = mat3(
			normalize(MODEL_MATRIX[0].xyz),
			normalize(MODEL_MATRIX[1].xyz),
			normalize(MODEL_MATRIX[2].xyz));
}

PomPlaneSample pom_eval_plane(
		vec2 pom_p_uv,
		vec2 pom_p_dx,
		vec2 pom_p_dy,
		vec3 pom_u_dir,
		vec3 pom_v_dir,
		vec3 pom_n_dir,
		vec3 pom_view_dir,
		vec3 pom_sun_dir_local,
		float pom_dist_w,
		bool pom_allow_march) {
	float pom_fp = max(length(pom_p_dx), length(pom_p_dy));
	float pom_fp_min = min(length(pom_p_dx), length(pom_p_dy));
	float pom_w = pom_allow_march ? pom_dist_w * pom_footprint_fade(pom_fp_min, 0.024, 0.085) : 0.0;
	vec3 pom_v_ts = pom_project_dir(pom_view_dir, pom_u_dir, pom_v_dir, pom_n_dir);
	vec3 pom_l_ts = pom_project_dir(pom_sun_dir_local, pom_u_dir, pom_v_dir, pom_n_dir);

	vec2 pom_final_uv = pom_p_uv;
	float pom_shadow = 1.0;
	if (pom_w > 0.01) {
		PomHit pom_hit = pom_march_2d(
				ormh_tex,
				pom_p_uv,
				pom_p_dx,
				pom_p_dy,
				pom_v_ts,
				pom_l_ts,
				pom_depth,
				pom_w,
				pom_min_steps,
				pom_max_steps,
				pom_binary_steps,
				pom_self_shadow);
		pom_final_uv = pom_hit.uv;
		pom_shadow = pom_hit.shadow;
	}

	vec3 pom_alb = textureGrad(albedo_tex, pom_final_uv, pom_p_dx, pom_p_dy).rgb;
	vec4 pom_ormh = textureGrad(ormh_tex, pom_final_uv, pom_p_dx, pom_p_dy);
	vec3 pom_tn = textureGrad(normal_tex, pom_final_uv, pom_p_dx, pom_p_dy).rgb * 2.0 - 1.0;
	// OpenGL normal map: +R = +U, +G = -V (image up), +B = +N.
	float pom_n_fade = 1.0 - smoothstep(0.035, 0.18, pom_fp);
	float pom_ns = normal_strength * mix(0.28, 1.0, pom_n_fade);
	vec3 pom_n_out = normalize(
			pom_u_dir * (pom_tn.x * pom_ns)
			- pom_v_dir * (pom_tn.y * pom_ns)
			+ pom_n_dir * max(pom_tn.z, 0.18));
	return PomPlaneSample(pom_alb, pom_n_out, pom_ormh, pom_shadow);
}

void fragment() {
	if (!IN_SHADOW_PASS && (lens_cut(VERTEX, FRAGCOORD.xy) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) {
		discard;
	}

	// Clean geometric derivatives computed in uniform control flow before any branches (L43 safe).
	vec2 pom_base_uv = UV * uv_scale;
	vec2 pom_uv_dx = dFdx(pom_base_uv);
	vec2 pom_uv_dy = dFdy(pom_base_uv);
	vec3 pom_dpdx = dFdx(VERTEX);
	vec3 pom_dpdy = dFdy(VERTEX);

	float pom_inv_tile = 1.0 / max(tile_metres, 0.25);
	vec3 pom_tp = (triplanar_world_space ? v_world_pos : v_local_pos) * pom_inv_tile;
	vec3 pom_tpx = dFdx(pom_tp);
	vec3 pom_tpy = dFdy(pom_tp);

	bool pom_can_march = !IN_SHADOW_PASS;
	float pom_cam_dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	float pom_dist_w = pom_distance_fade(pom_cam_dist, pom_fade_start, pom_fade_end);
	vec3 pom_view_w = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 pom_sun_w = normalize(pom_sun_dir);
	vec3 pom_wn = normalize(v_world_normal);

	vec3 pom_albedo = vec3(1.0);
	vec4 pom_ormh = vec4(1.0, 0.8, 0.0, 0.5);
	float pom_shadow = 1.0;
	vec3 pom_view_normal = normalize(NORMAL);

	if (triplanar_mode) {
		vec3 pom_sn = triplanar_world_space ? pom_wn : normalize(v_local_normal);
		vec3 pom_tw = max(pow(abs(pom_sn), vec3(7.0)) - 0.002, vec3(0.0));
		pom_tw /= max(pom_tw.x + pom_tw.y + pom_tw.z, 0.0001);

		vec3 pom_view_sp = triplanar_world_space ? pom_view_w : normalize(transpose(v_model_rot) * pom_view_w);
		vec3 pom_sun_sp = triplanar_world_space ? pom_sun_w : normalize(transpose(v_model_rot) * pom_sun_w);

		vec3 pom_alb_acc = vec3(0.0);
		vec4 pom_ormh_acc = vec4(0.0);
		vec3 pom_nrm_acc = vec3(0.0);
		float pom_shd_acc = 0.0;

		if (pom_tw.x > 0.001) {
			vec3 pom_nx = vec3(pom_sn.x >= 0.0 ? 1.0 : -1.0, 0.0, 0.0);
			PomPlaneSample pom_sx = pom_eval_plane(
					vec2(pom_tp.z, -pom_tp.y),
					vec2(pom_tpx.z, -pom_tpx.y),
					vec2(pom_tpy.z, -pom_tpy.y),
					vec3(0.0, 0.0, 1.0),
					vec3(0.0, -1.0, 0.0),
					pom_nx,
					pom_view_sp,
					pom_sun_sp,
					pom_dist_w,
					pom_can_march && pom_tw.x > 0.12);
			pom_alb_acc += pom_sx.albedo * pom_tw.x;
			pom_ormh_acc += pom_sx.ormh * pom_tw.x;
			pom_nrm_acc += pom_sx.normal_space * pom_tw.x;
			pom_shd_acc += pom_sx.shadow * pom_tw.x;
		}
		if (pom_tw.y > 0.001) {
			vec3 pom_ny = vec3(0.0, pom_sn.y >= 0.0 ? 1.0 : -1.0, 0.0);
			PomPlaneSample pom_sy = pom_eval_plane(
					vec2(pom_tp.x, pom_tp.z),
					vec2(pom_tpx.x, pom_tpx.z),
					vec2(pom_tpy.x, pom_tpy.z),
					vec3(1.0, 0.0, 0.0),
					vec3(0.0, 0.0, 1.0),
					pom_ny,
					pom_view_sp,
					pom_sun_sp,
					pom_dist_w,
					pom_can_march && pom_tw.y > 0.12);
			pom_alb_acc += pom_sy.albedo * pom_tw.y;
			pom_ormh_acc += pom_sy.ormh * pom_tw.y;
			pom_nrm_acc += pom_sy.normal_space * pom_tw.y;
			pom_shd_acc += pom_sy.shadow * pom_tw.y;
		}
		if (pom_tw.z > 0.001) {
			vec3 pom_nz = vec3(0.0, 0.0, pom_sn.z >= 0.0 ? 1.0 : -1.0);
			PomPlaneSample pom_sz = pom_eval_plane(
					vec2(pom_tp.x, -pom_tp.y),
					vec2(pom_tpx.x, -pom_tpx.y),
					vec2(pom_tpy.x, -pom_tpy.y),
					vec3(1.0, 0.0, 0.0),
					vec3(0.0, -1.0, 0.0),
					pom_nz,
					pom_view_sp,
					pom_sun_sp,
					pom_dist_w,
					pom_can_march && pom_tw.z > 0.12);
			pom_alb_acc += pom_sz.albedo * pom_tw.z;
			pom_ormh_acc += pom_sz.ormh * pom_tw.z;
			pom_nrm_acc += pom_sz.normal_space * pom_tw.z;
			pom_shd_acc += pom_sz.shadow * pom_tw.z;
		}

		pom_albedo = pom_alb_acc;
		pom_ormh = pom_ormh_acc;
		pom_shadow = pom_shd_acc;
		vec3 pom_world_n = triplanar_world_space ? normalize(pom_nrm_acc) : normalize(v_model_rot * normalize(pom_nrm_acc));
		pom_view_normal = normalize(mat3(VIEW_MATRIX) * pom_world_n);
	} else {
		// Build an exact +U / +V view-space tangent basis from screen-space UV derivatives
		// so both tangented and untangented meshes match OpenGL normal & POM signs identically.
		vec3 pom_n_v = normalize(NORMAL);
		float pom_det = pom_uv_dx.x * pom_uv_dy.y - pom_uv_dx.y * pom_uv_dy.x;
		vec3 pom_u_v = TANGENT;
		vec3 pom_v_v = BINORMAL;
		if (abs(pom_det) > 1e-10) {
			float pom_inv_det = 1.0 / pom_det;
			vec3 pom_tu = (pom_dpdx * pom_uv_dy.y - pom_dpdy * pom_uv_dx.y) * pom_inv_det;
			vec3 pom_tv = (pom_dpdy * pom_uv_dx.x - pom_dpdx * pom_uv_dy.x) * pom_inv_det;
			vec3 pom_tu_orth = pom_tu - pom_n_v * dot(pom_n_v, pom_tu);
			vec3 pom_tv_orth = pom_tv - pom_n_v * dot(pom_n_v, pom_tv);
			if (dot(pom_tu_orth, pom_tu_orth) > 1e-12 && dot(pom_tv_orth, pom_tv_orth) > 1e-12) {
				pom_u_v = normalize(pom_tu_orth);
				pom_v_v = normalize(pom_tv_orth);
			}
		}
		vec3 pom_sun_v = normalize(mat3(VIEW_MATRIX) * pom_sun_w);
		PomPlaneSample pom_uv_s = pom_eval_plane(
				pom_base_uv,
				pom_uv_dx,
				pom_uv_dy,
				pom_u_v,
				pom_v_v,
				pom_n_v,
				normalize(VIEW),
				pom_sun_v,
				pom_dist_w,
				pom_can_march);
		pom_albedo = pom_uv_s.albedo;
		pom_ormh = pom_uv_s.ormh;
		pom_shadow = pom_uv_s.shadow;
		pom_view_normal = pom_uv_s.normal_space;
	}

	vec3 pom_col = pom_albedo * tint_color.rgb;
	if (use_vertex_color) {
		pom_col *= COLOR.rgb;
	}

	float pom_cavity_ao = mix(1.0, pom_ormh.r, ao_strength);
	float pom_rough = clamp(pom_ormh.g * roughness_scale, 0.08, 0.98);
	float pom_metal = clamp(pom_ormh.b * metallic_scale, 0.0, 1.0);

	// Subtle weathered dust settling inside recessed upward-facing hollows.
	if (top_dust_strength > 0.001) {
		float pom_up = smoothstep(0.45, 0.92, pom_wn.y);
		float pom_hollow = 1.0 - smoothstep(0.18, 0.72, pom_ormh.a);
		float pom_dust = pom_up * pom_hollow * top_dust_strength;
		pom_col = mix(pom_col, vec3(0.42, 0.36, 0.29), pom_dust);
		pom_rough = mix(pom_rough, 0.94, pom_dust);
		pom_metal *= (1.0 - pom_dust);
	}

	// Fold soft directional POM self-shadowing natively into Forward+ PBR lighting via AO & SPECULAR.
	float pom_ao = clamp(pom_cavity_ao * mix(1.0, pom_shadow, 0.82), 0.14, 1.0);
	float pom_ao_affect = clamp(mix(0.35, 0.94, 1.0 - pom_shadow), 0.35, 0.94);

	ALBEDO = pom_col;
	NORMAL = pom_view_normal;
	ROUGHNESS = pom_rough;
	METALLIC = pom_metal;
	SPECULAR = specular_strength * mix(0.28, 1.0, pom_shadow);
	AO = pom_ao;
	AO_LIGHT_AFFECT = pom_ao_affect;
}
