shader_type spatial;
render_mode cull_disabled;

uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 cliff;
varying vec3 outward;

void vertex() {
	cliff = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	outward = MODEL_NORMAL_MATRIX * NORMAL;
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(outward);
	vec3 p = cliff;
	float range_m = length(CAMERA_POSITION_WORLD - p);
	vec2 shelf = vec2(p.x - 0.33 * p.z, p.z + 0.29 * p.x);
	vec3 fold = texture(erosion, shelf * 0.0017).rgb;
	float bed = dot(p, vec3(0.089, 1.0, -0.077)) + 27.0 * fold.r + 12.0 * fold.g;
	vec2 wall = vec2(p.x + p.z, bed);
	vec3 grit = texture(erosion, wall * vec2(0.011, 0.022)).rgb;
	vec3 chip = texture(erosion, wall * vec2(0.026, 0.040) + vec2(fold.g, grit.r) * 0.24).rgb;
	float step_m = 0.095 * bed + grit.r * 0.33;
	float layer = cos(step_m * TAU);
	float ledge = 1.0 - smoothstep(-0.992, -0.85 + fwidth(step_m), layer);
	float calcite = smoothstep(0.84, 1.05, layer + 0.15 * (grit.g - 0.45));
	float undercut = smoothstep(0.23, 0.76, grit.g * 0.68 + chip.r * 0.32);
	float light = smoothstep(-0.68, 0.56, dot(n, vec3(-0.67, 0.54, -0.51)));
	vec3 rust = COLOR.rgb * (0.71 + 0.41 * grit.r + 0.44 * (chip.g - 0.38));
	rust = mix(rust, vec3(0.83, 0.49, 0.25), calcite * undercut * 0.25);
	rust *= 1.0 - 0.30 * ledge * (1.0 - smoothstep(0.14, 0.5, fwidth(step_m)));
	vec3 rose = mix(vec3(0.167, 0.131, 0.181), rust * vec3(1.18, 1.00, 0.90), 0.31 + 0.69 * light);
	// Warm golden backlit aerial perspective strictly on distant mesas (185-900m) so foreground pops in 3D.
	float air = clamp(smoothstep(185.0, 900.0, range_m) * 0.62 + 0.28 * (1.0 - smoothstep(22.0, 210.0, p.y + 49.0 * fold.b)), 0.0, 0.78);
	vec3 haze = mix(vec3(0.42, 0.56, 0.68), vec3(0.95, 0.74, 0.50), smoothstep(0.08, 0.92, light * (0.50 + fold.r)));
	ALBEDO = rose * (1.0 - air);
	EMISSION = rose * vec3(0.14, 0.12, 0.14) * (1.0 - air * 0.7) + haze * air * 0.98;
	ROUGHNESS = 0.94;
}
