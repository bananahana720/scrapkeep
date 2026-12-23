shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Hooded zip-line work lamp shader: weathered steel fitting + bulb with a traveling runway pulse.
// Vertex colour encodes role: r > 0.5 marks the glass bulb; r <= 0.5 marks the dark steel hood/clamp.
uniform vec4 steel_color : source_color = vec4(0.17, 0.18, 0.18, 1.0);
uniform vec4 bulb_base : source_color = vec4(0.95, 0.74, 0.42, 1.0);
uniform float run_phase = 0.0;
uniform float pulse_amp = 1.0;
uniform float emit_peak = 2.6;
uniform float emit_idle = 0.62;

varying float v_is_bulb;
varying float v_along;

void vertex() {
	v_is_bulb = COLOR.r;
	// INSTANCE_CUSTOM.x stores normalized distance [0..1] along the cable toward arrival end.
	v_along = INSTANCE_CUSTOM.x;
}

void fragment() {
	// A lamp between the eye and the ball gives way like the cable it hangs on.
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	if (v_is_bulb > 0.5) {
		float d = abs(fract(v_along - run_phase + 0.5) - 0.5);
		float chase = (1.0 - smoothstep(0.0, 0.14, d)) * pulse_amp;
		// Even between chases, bulbs keep a warm filament glow visible from behind the takeoff hoop.
		float energy = emit_idle + (emit_peak - emit_idle) * chase;
		ALBEDO = mix(bulb_base.rgb * 0.90, vec3(1.0, 0.96, 0.86), chase * 0.60);
		EMISSION = ALBEDO * energy;
		ROUGHNESS = 0.16;
		METALLIC = 0.0;
	} else {
		ALBEDO = steel_color.rgb;
		EMISSION = vec3(0.0);
		ROUGHNESS = 0.60;
		METALLIC = 0.62;
	}
}
