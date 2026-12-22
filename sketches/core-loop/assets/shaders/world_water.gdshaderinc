#ifndef WORLD_WATER
#define WORLD_WATER

// Coordinates are metres along and across the bed. Supply the distance
// travelled separately so a ride can use its own water clock and speed.
vec3 water_current(sampler2D noise_map, vec2 bed, float travel) {
	vec2 advected = bed - vec2(travel, 0.0);
	vec2 warp = texture(noise_map, advected * vec2(0.051, 0.107)).rg - 0.48;
	vec2 thread = advected + warp * vec2(1.8, 0.82);
	vec2 curl = texture(noise_map, thread.yx * vec2(0.46, 0.105)).rg - 0.48;
	vec2 fine = texture(noise_map, thread * vec2(0.27, 1.13) + curl * 0.14).rg - 0.48;
	float lace = 0.5 + warp.x * 0.43 + curl.y * 0.55 + fine.x * 0.32;
	return vec3(0.55 * warp + 0.74 * curl + 0.42 * fine, lace);
}

#ifdef WATER_REFLECTION
uniform sampler2D water_scene : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D water_depth : hint_depth_texture, repeat_disable, filter_nearest;

// Project in view space. The depth buffer contains opaque geometry only.
// Reversed Z lets us compare depths without reconstructing a world position.
vec4 water_trace(vec3 start, vec3 ray, mat4 projection) {
	vec4 origin = projection * vec4(start, 1.0);
	vec4 step_clip = projection * vec4(ray, 0.0);
	float near_m = 0.0;
	float far_m = max(0.085, -start.z * 0.005);
	for (int i = 0; i < 16; i++) {
		vec4 clip = origin + far_m * step_clip;
		if (clip.w < 0.05 || max(abs(clip.x), abs(clip.y)) >= clip.w) {
			break;
		}
		vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
		float z = textureLod(water_depth, uv, 0.0).r;
		if (z * clip.w >= clip.z) {
			for (int j = 0; j < 4; j++) {
				float probe_m = (near_m + far_m) * 0.5;
				vec4 sample_clip = origin + probe_m * step_clip;
				vec2 sample_uv = sample_clip.xy / sample_clip.w * 0.5 + 0.5;
				float sample_z = textureLod(water_depth, sample_uv, 0.0).r;
				if (sample_z * sample_clip.w >= sample_clip.z) {
					far_m = probe_m;
					uv = sample_uv;
					clip = sample_clip;
					z = sample_z;
				} else {
					near_m = probe_m;
				}
			}
			// Occluding foreground objects and off-screen hits fade into the canyon.
			vec2 edge = min(uv, 1.0 - uv);
			float weight = smoothstep(0.0, 0.055, min(edge.x, edge.y));
			float excess = (z * clip.w - clip.z) / max(z + projection[2].z, 0.00001);
			weight *= 1.0 - smoothstep(0.12, 0.42 + 0.06 * far_m, excess);
			return vec4(textureLod(water_scene, uv, 0.0).rgb, weight);
		}
		near_m = far_m;
		far_m = far_m * 1.48 + 0.075;
	}
	return vec4(0.0);
}
#endif
#endif
