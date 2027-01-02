shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_roughness : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float uv_scale = 0.095;
uniform float detail_strength = 0.82;
uniform float normal_depth = 1.05;

varying vec3 world_pos;
varying vec3 world_nrm;

vec3 tri_sample(sampler2D tex, vec3 p, vec3 w) {
	vec3 sx = texture(tex, p.zy).rgb;
	vec3 sy = texture(tex, p.xz).rgb;
	vec3 sz = texture(tex, p.xy).rgb;
	return sx * w.x + sy * w.y + sz * w.z;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(world_nrm);
	vec3 w = pow(abs(wn), vec3(5.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 p = world_pos * uv_scale;

	float fade = env_footprint_fade(world_pos, uv_scale, 0.25, 1.15);
	vec3 tex_col = tri_sample(stone_albedo, p, w);
	float rough_val = tri_sample(stone_roughness, p, w).r;
	vec3 nrm_sample = tri_sample(stone_normal, p, w);

	// Shift warm clay vertex tints toward NB3's weathered pale cream-limestone.
	float luma = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	vec3 limestone_cap = vec3(0.92, 0.90, 0.84) * mix(0.74, 1.14, smoothstep(0.12, 0.78, luma));
	vec3 fluted_wall = vec3(0.77, 0.36, 0.19) * mix(0.48, 1.04, smoothstep(0.08, 0.72, luma));
	vec3 base_stone = mix(fluted_wall, limestone_cap, smoothstep(0.38, 0.78, wn.y));
	vec3 albedo = mix(COLOR.rgb, base_stone, 0.64);
	albedo *= mix(vec3(1.0), clamp(tex_col * 1.16, vec3(0.38), vec3(1.22)), detail_strength * fade);

	float low = smoothstep(0.02, 0.35, 0.72 - env_luma(tex_col)) * fade;
	albedo = env_top_dust(albedo, wn.y, 0.60 * low);

	ALBEDO = albedo;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), nrm_sample, fade);
	NORMAL_MAP_DEPTH = normal_depth * fade;
	ROUGHNESS = clamp(mix(0.92, mix(0.76, 0.97, rough_val), fade), 0.72, 0.98);
	METALLIC = 0.0;
	SPECULAR = 0.18;
}
