#ifndef SCRAPKEEP_BAKED_GI
#define SCRAPKEEP_BAKED_GI

// World-space baked Global Illumination map (src/presentation/baked_gi_field.gd):
// RGB carries 2-bounce indirect terrain radiosity; A carries 8-direction hemispherical sky visibility (0.35..1.0).
// Neutral fallback when inactive or on low preset: gi_bounds.z <= 0.0 -> vec4(0.0, 0.0, 0.0, 1.0).
global uniform sampler2D gi_field : filter_linear, repeat_disable;
global uniform vec4 gi_bounds;

vec4 baked_gi_sample(vec3 gi_world_pos) {
	if (gi_bounds.z <= 0.0 || gi_bounds.w <= 0.0) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	vec2 gi_uv = (gi_world_pos.xz - gi_bounds.xy) / gi_bounds.zw;
	vec2 gi_edge = smoothstep(vec2(0.0), vec2(0.03), gi_uv) * smoothstep(vec2(0.0), vec2(0.03), vec2(1.0) - gi_uv);
	float gi_mask = gi_edge.x * gi_edge.y;
	if (gi_mask <= 0.0) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	vec4 gi_raw = texture(gi_field, clamp(gi_uv, vec2(0.0), vec2(1.0)));
	return mix(vec4(0.0, 0.0, 0.0, 1.0), gi_raw, gi_mask);
}

#endif
