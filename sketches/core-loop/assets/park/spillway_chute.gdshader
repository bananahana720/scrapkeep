shader_type spatial;
render_mode cull_disabled;

global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D whitewater : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

void vertex() {
	float spray = smoothstep(0.34, 0.97, UV.y);
	float gust = sin(14.0 * UV.y + COLOR.g * 23.0 + UV.x * 6.0 - 5.7 * TIME * water_flow_scale);
	VERTEX.x += 0.21 * gust * spray;
	// Bury the falling sheet beneath the runout without moving the splash lip.
	VERTEX.y -= 0.48 * smoothstep(0.90, 1.0, UV.y);
	VERTEX.z += 0.14 * sin(8.0 * UV.x + 3.0 * gust) * spray;
}

void fragment() {
	float t = TIME * water_flow_scale;
	vec2 fall = vec2(UV.x, UV.y - t * (0.78 + 0.41 * COLOR.g));
	vec2 warp = texture(erosion, fall * vec2(0.84, 0.67) + COLOR.g).rg;
	vec3 braid = texture(whitewater, fall * vec2(1.72, 0.54) + warp * 0.10).rgb;
	vec2 fine = vec2(UV.x * 5.8, UV.y * 1.38 - 2.24 * t);
	vec3 drops = texture(erosion, fine + 0.23 * warp + COLOR.g).rgb;
	float hem = abs(UV.x - 0.5) * 2.0;
	float mist = smoothstep(0.7, 1.01, UV.y);
	float strand = mix(braid.r, drops.g, 0.49);
	float gap = 0.81 * hem * hem + 0.72 * (1.0 - strand) + 0.57 * max(0.0, UV.y - 1.0);
	if (gap > 1.01 || UV.y > 1.03 + 0.22 * drops.r) {
		discard;
	}
	float foam = smoothstep(0.52, 0.81, 0.47 * warp.g + 0.67 * strand + mist * 0.36 + 0.14 * hem);
	vec3 chute = mix(vec3(0.018, 0.26, 0.34), vec3(0.23, 0.78, 0.76), smoothstep(0.23, 0.71, warp.r));
	chute = mix(chute, vec3(0.82, 0.98, 0.95), foam);
	chute *= COLOR.r * (0.32 + 0.68 * smoothstep(0.0, 0.32, UV.y)) * (0.74 + 0.49 * drops.g);
	ALBEDO = chute;
	float light = smoothstep(0.38, 0.78, drops.g + 0.22 * warp.r);
	EMISSION = chute * vec3(0.55, 0.78, 0.83) * (0.89 + 0.43 * mist + 0.38 * light);
	EMISSION += vec3(0.10, 0.18, 0.19) * smoothstep(102.0, 262.0, length(VERTEX));
	ROUGHNESS = 0.27 + 0.4 * foam;
	SPECULAR = 0.32;
}
