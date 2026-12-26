// The bell at the end of a cable: steel, copper flange, amber face, as the vertex colour says.
uniform float run_phase = 0.0;
uniform float pulse_amp = 1.0;

varying vec3 v_col;
varying float v_is_amber;

struct Bell {
	vec3 albedo;
	float rough;
	float metal;
	vec3 glow;
};

void vertex() {
	v_col = COLOR.rgb;
	// Amber end-cap sits forward (+Z) and brighter warm yellow-red than steel/copper.
	v_is_amber = step(0.65, COLOR.r) * step(0.35, COLOR.g) * (1.0 - step(0.45, COLOR.b));
}

Bell bell(vec3 col, float is_amber) {
	float d = abs(fract(1.0 - run_phase + 0.5) - 0.5);
	float pulse = (1.0 - smoothstep(0.0, 0.22, d)) * pulse_amp;
	// SurfaceTool vertex colors arrive in sRGB; convert to linear so charcoal steel stays dark gunmetal.
	vec3 lin_col = pow(max(col, vec3(0.0)), vec3(2.2));
	return Bell(lin_col, mix(0.62, 0.24, is_amber), mix(0.42, 0.10, is_amber), lin_col * (is_amber * (0.35 + 1.15 * pulse)));
}
