shader_type spatial;

// Glazed banks accelerate a rider in either direction. Keep the paired
// runners continuous under the worn ceramic chevrons.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
instance uniform vec4 channel;
instance uniform vec3 extent;
varying vec2 metres;

void vertex() {
	vec2 rel = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz - channel.xy;
	metres = vec2(abs(dot(rel, vec2(channel.w, -channel.z))), dot(rel, channel.zw));
}

void fragment() {
	vec2 p = metres;
	vec3 flow = texture(erosion, p * vec2(0.16, 0.035)).rgb;
	vec3 grit = texture(erosion, p * vec2(0.55, 0.25) + 0.25 * flow.rg).rgb;
	float edge = min(min(p.x - extent.y, extent.z - p.x), extent.x - abs(p.y));
	float cut = edge - 0.91 * (flow.r - 0.34) - 0.54 * (grit.r - 0.49);
	if (cut < 0.05) {
		discard;
	}
	float wet = smoothstep(0.07, 1.57, cut);
	float track = (p.x - extent.y) / (extent.z - extent.y);
	float stripe = abs(track - 0.5);
	float rails = 1.0 - smoothstep(0.006, 0.025, abs(stripe - 0.341));
	float joint = abs(fract((p.y + extent.x) / 5.97 + 0.50) - 0.50);
	float notch = abs(joint - 0.14 - 0.65 * stripe);
	float arrow = (1.0 - smoothstep(0.019, 0.058, notch)) * (1.0 - smoothstep(0.17, 0.28, stripe));
	float grit_mask = smoothstep(0.24, 0.56, grit.g * 0.74 + 0.26 * flow.r);
	vec3 tile = mix(vec3(0.025, 0.092, 0.108), vec3(0.047, 0.371, 0.357), 0.23 + 0.68 * flow.r);
	vec3 clay = mix(vec3(0.17, 0.048, 0.022), vec3(0.59, 0.25, 0.109), flow.g);
	vec3 glaze = mix(clay, tile, wet);
	glaze *= max(0.25, 1.02 + 1.71 * (grit.g - 0.46) + 0.73 * (flow.g - 0.50));
	glaze *= 0.58 + 0.42 * smoothstep(0.0, 0.006 + fwidth(joint), joint);
	float mark = max(rails, arrow) * (0.49 + 0.51 * grit_mask);
	ALBEDO = mix(glaze, vec3(0.75, 0.80, 0.55), mark);
	ROUGHNESS = mix(0.72, 0.16 + 0.17 * grit.g, wet);
	SPECULAR = 0.48;
	EMISSION = ALBEDO * vec3(0.14, 0.21, 0.23) + vec3(0.059, 0.19, 0.15) * mark;
}
