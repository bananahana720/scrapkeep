#ifndef SCRAPKEEP_PLANAR_MIRROR
#define SCRAPKEEP_PLANAR_MIRROR

// Real-time half-resolution planar reflection published by src/presentation/planar_mirror.gd.
// planar_mirror_vp is the reflected camera's View-Projection (OpenGL NDC +Y up);
// planar_mirror_box is vec4(min_x, min_z, max_x, max_z) of the active surface;
// planar_mirror_active fades 0..1 when entering/leaving range or visibility.
global uniform sampler2D planar_mirror_tex : filter_linear, repeat_disable;
global uniform float planar_mirror_active;
global uniform mat4 planar_mirror_vp;
global uniform vec4 planar_mirror_box;

// Samples the live planar mirror along world-space reflected ray `refl_ray` from `world_pos`.
// Returns vec4(rgb, coverage) where coverage is 0 outside the active surface box or mirror frustum.
vec4 planar_mirror_sample(vec3 world_pos, vec3 refl_ray, float reach) {
	if (planar_mirror_active <= 0.001) {
		return vec4(0.0);
	}
	vec2 pm_min = world_pos.xz - planar_mirror_box.xy;
	vec2 pm_max = planar_mirror_box.zw - world_pos.xz;
	float pm_edge = min(min(pm_min.x, pm_min.y), min(pm_max.x, pm_max.y));
	float pm_box = smoothstep(-0.75, 0.75, pm_edge);
	if (pm_box <= 0.0) {
		return vec4(0.0);
	}
	vec3 pm_dir = normalize(vec3(refl_ray.x, max(refl_ray.y, 0.02), refl_ray.z));
	vec4 pm_clip = planar_mirror_vp * vec4(world_pos + pm_dir * reach, 1.0);
	if (pm_clip.w <= 0.001) {
		return vec4(0.0);
	}
	vec2 pm_ndc = pm_clip.xy / pm_clip.w;
	// Reflected camera basis flips X (preserving right-handed winding); Godot's
	// Camera3D.get_camera_projection() uses +Y up while ViewportTexture V=0 is top.
	vec2 pm_uv = vec2(pm_ndc.x * 0.5 + 0.5, 0.5 - pm_ndc.y * 0.5);
	vec2 pm_rim = smoothstep(vec2(-0.08), vec2(0.03), min(pm_uv, 1.0 - pm_uv));
	float pm_cov = pm_rim.x * pm_rim.y * pm_box;
	if (pm_cov <= 0.0) {
		return vec4(0.0);
	}
	vec2 pm_safe = clamp(pm_uv, vec2(0.002), vec2(0.998));
	return vec4(textureLod(planar_mirror_tex, pm_safe, 0.0).rgb, pm_cov);
}

#endif
