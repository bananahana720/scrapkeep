shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Arrival bell-bumper end-stop fitting at the end of a zip cable.
// Vertex color carries the real metal/copper/amber parts (rough/metallic steel body + warm copper flange + amber face).
uniform float run_phase = 0.0;
uniform float pulse_amp = 1.0;

varying vec3 v_col;
varying float v_is_amber;

void vertex() {
	v_col = COLOR.rgb;
	// Amber end-cap sits forward (+Z) and brighter warm yellow-red than steel/copper.
	v_is_amber = step(0.65, COLOR.r) * step(0.35, COLOR.g) * (1.0 - step(0.45, COLOR.b));
}

void fragment() {
	float d = abs(fract(1.0 - run_phase + 0.5) - 0.5);
	float pulse = (1.0 - smoothstep(0.0, 0.22, d)) * pulse_amp;
	ALBEDO = v_col;
	ROUGHNESS = mix(0.56, 0.24, v_is_amber);
	METALLIC = mix(0.52, 0.12, v_is_amber);
	EMISSION = v_col * (v_is_amber * (0.28 + 1.05 * pulse));
}
