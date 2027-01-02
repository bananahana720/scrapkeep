shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The ground answers the step: under everybody who came down on this beat a ring of dust runs out.
uniform float beat_share = 0.0;

void vertex() {
	VERTEX.xz *= mix(0.35, 1.0, sqrt(clamp(beat_share / 0.5, 0.0, 1.0)));
	VERTEX.y += 0.05;
}

void fragment() {
	float out_most = length(UV - 0.5) * 2.0;
	float ring = smoothstep(0.35, 0.8, out_most) * (1.0 - smoothstep(0.8, 1.0, out_most));
	ALBEDO = vec3(0.80, 0.68, 0.52);
	ALPHA = ring * 0.55 * (1.0 - smoothstep(0.1, 0.5, beat_share));
}
