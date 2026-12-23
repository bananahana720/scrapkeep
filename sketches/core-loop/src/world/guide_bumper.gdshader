shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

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
	// The bell gives way like the cable it ends, so it never covers the ball that arrives.
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	float d = abs(fract(1.0 - run_phase + 0.5) - 0.5);
	float pulse = (1.0 - smoothstep(0.0, 0.22, d)) * pulse_amp;
	// SurfaceTool vertex colors arrive in sRGB; convert to linear so charcoal steel stays dark gunmetal.
	vec3 lin_col = pow(max(v_col, vec3(0.0)), vec3(2.2));
	ALBEDO = lin_col;
	ROUGHNESS = mix(0.62, 0.24, v_is_amber);
	METALLIC = mix(0.42, 0.10, v_is_amber);
	EMISSION = lin_col * (v_is_amber * (0.35 + 1.15 * pulse));
}
