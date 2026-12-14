shader_type spatial;
render_mode cull_disabled;

uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 cliff;
varying vec3 outward;

void vertex() {
	cliff = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	outward = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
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
	float air = smoothstep(160.0, 2300.0, range_m) * 0.46 + 0.34 * (1.0 - smoothstep(18.0, 199.0, p.y + 49.0 * fold.b));
	vec3 haze = mix(vec3(0.28, 0.39, 0.50), vec3(0.83, 0.61, 0.43), smoothstep(0.15, 0.98, light * (0.43 + fold.r)));
	ALBEDO = rose * (1.0 - air);
	EMISSION = rose * vec3(0.23, 0.19, 0.21) + haze * air;
	ROUGHNESS = 0.94;
}
