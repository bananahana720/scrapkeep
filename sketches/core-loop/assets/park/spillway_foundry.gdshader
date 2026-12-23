shader_type spatial;
render_mode cull_disabled;

// Worn steel pressure works. The low vertex-alpha islands are inset lamps.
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
	float lamp = 1.0 - smoothstep(0.25, 0.48, COLOR.a);
	vec2 wall = position_m.xy + vec2(0.37, -0.21) * position_m.z;
	vec3 scale = texture(erosion, wall * vec2(0.082, 0.038)).rgb;
	vec3 scab = texture(erosion, wall * 0.54 + scale.r * 0.19).rgb;
	float grime = smoothstep(0.57, 0.81, scale.r * 0.69 + scab.g * 0.31);
	float edge = smoothstep(0.56, 0.92, dot(n, normalize(vec3(-0.44, 0.84, -0.31))));
	float flake = smoothstep(0.68, 0.80, scab.r * 0.68 + scale.g * 0.32);
	vec3 steel = mix(vec3(0.075, 0.068, 0.062), vec3(0.35, 0.32, 0.28), smoothstep(0.02, 0.85, tone));
	vec3 shade = steel * (0.76 + 0.48 * scale.g + 0.92 * (scab.g - 0.42));
	shade *= 1.0 - 0.28 * grime;
	shade = mix(shade, vec3(0.54, 0.28, 0.11), flake * 0.68);
	ALBEDO = shade * (1.0 + 0.24 * edge);
	ROUGHNESS = clamp(0.46 + 0.30 * scab.g + 0.18 * grime - 0.12 * edge, 0.38, 0.94);
	METALLIC = 0.52 - grime * 0.31;
	EMISSION = vec3(0.95, 0.58, 0.26) * lamp * 1.15;
	float haze = smoothstep(79.0, 257.0, length(VERTEX)) * (0.15 + 0.11 * scale.g);
	ALBEDO *= 1.0 - haze;
	EMISSION = mix(EMISSION, vec3(0.34, 0.57, 0.62), haze);
}
