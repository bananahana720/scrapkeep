shader_type spatial;
render_mode cull_disabled;

// Worn mid-grey-brown steel pressure works. Only warm low-alpha islands are lamps.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 position_m;
varying vec3 plane;

void vertex() {
	position_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	plane = MODEL_NORMAL_MATRIX * NORMAL;
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(plane) * (FRONT_FACING ? 1.0 : -1.0);
	float tone = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
	float warm_lamp = step(COLOR.b + 0.05, COLOR.r);
	float low_a = 1.0 - smoothstep(0.25, 0.48, COLOR.a);
	float lamp = low_a * warm_lamp;
	float opening = low_a * (1.0 - warm_lamp) * (1.0 - smoothstep(0.04, 0.12, tone));
	vec2 wall = position_m.xy + vec2(0.37, -0.21) * position_m.z;
	vec3 scale = texture(erosion, wall * vec2(0.082, 0.038)).rgb;
	vec3 scab = texture(erosion, wall * 0.54 + scale.r * 0.19).rgb;
	float grime = smoothstep(0.50, 0.78, scale.r * 0.69 + scab.g * 0.31);
	float edge = smoothstep(0.52, 0.90, dot(n, normalize(vec3(-0.44, 0.84, -0.31))));
	float wear = smoothstep(0.08, 0.38, tone);
	float rim = smoothstep(0.22, 0.44, tone);
	vec3 steel = mix(vec3(0.20, 0.185, 0.17), vec3(0.38, 0.35, 0.32), wear);
	steel = mix(steel, vec3(0.66, 0.62, 0.56), rim);
	vec3 shade = steel * (0.84 + 0.34 * scale.g + 0.56 * (scab.g - 0.42));
	shade *= 1.0 - 0.22 * grime;
	float rust_patch = smoothstep(0.46, 0.68, scale.r * 0.72 + scab.r * 0.28) * (0.45 + 0.55 * grime);
	shade = mix(shade, vec3(0.46, 0.22, 0.09), rust_patch * 0.72);
	shade = mix(shade, vec3(0.045, 0.042, 0.040), opening);
	ALBEDO = shade * (1.0 + 0.28 * edge);
	ROUGHNESS = clamp(0.56 + 0.26 * scab.g + 0.12 * grime - 0.18 * edge, 0.40, 0.90);
	METALLIC = (0.26 - grime * 0.16) * (1.0 - opening);
	EMISSION = vec3(0.95, 0.58, 0.26) * lamp * 0.55;
	float haze = smoothstep(79.0, 257.0, length(VERTEX)) * (0.15 + 0.11 * scale.g);
	ALBEDO *= 1.0 - haze;
	EMISSION = mix(EMISSION, vec3(0.34, 0.57, 0.62), haze);
}
