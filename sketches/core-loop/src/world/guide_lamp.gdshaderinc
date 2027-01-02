// The hooded work lamp of a cable: weathered steel fitting and a bulb with a runway pulse that travels along the cable.
// Vertex colour encodes role: r > 0.5 marks the glass bulb; r <= 0.5 marks the dark steel hood/clamp.
// Each lamp is drawn by one paint only: whole by guide_lamp, thinned by guide_lamp_fade (lamp_fade.gd). LAMP_AWAY(gone) says
// which lamps the paint that includes this leaves out.
uniform vec4 steel_color : source_color = vec4(0.17, 0.18, 0.18, 1.0);
uniform vec4 bulb_base : source_color = vec4(0.95, 0.74, 0.42, 1.0);
uniform float run_phase = 0.0;
uniform float pulse_amp = 1.0;
uniform float emit_peak = 2.6;
uniform float emit_idle = 0.62;
// Above 0 while a ball comes at the hoop from the wrong side.
uniform float called = 0.0;

varying float v_is_bulb;
varying float v_along;
varying float v_gone;

struct Lamp {
	vec3 albedo;
	float rough;
	float metal;
	vec3 glow;
};

void vertex() {
	v_is_bulb = COLOR.r;
	// INSTANCE_CUSTOM.x stores normalized distance [0..1] along the cable toward arrival end, y how much of the lamp is gone.
	v_along = INSTANCE_CUSTOM.x;
	v_gone = INSTANCE_CUSTOM.y;
	if (LAMP_AWAY(v_gone)) {
		VERTEX = vec3(0.0);
	}
}

Lamp lamp(float is_bulb, float along) {
	if (is_bulb <= 0.5) {
		return Lamp(steel_color.rgb, 0.60, 0.62, vec3(0.0));
	}
	float d = abs(fract(along - run_phase + 0.5) - 0.5);
	float chase = (1.0 - smoothstep(0.0, 0.14, d)) * pulse_amp;
	// Even between chases, bulbs keep a warm filament glow visible from behind the takeoff hoop.
	float energy = (emit_idle + (emit_peak - emit_idle) * chase) * (1.0 + called);
	vec3 glass = mix(bulb_base.rgb * 0.90, vec3(1.0, 0.96, 0.86), chase * 0.60);
	return Lamp(glass, 0.16, 0.0, glass * energy);
}
