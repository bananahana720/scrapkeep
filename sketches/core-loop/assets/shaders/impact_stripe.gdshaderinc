// Only the interior pattern recedes. Boundary geometry, timing and
// opacity remain independent of the metal crossing a warning.
global uniform vec4 impact_stripe_focus;

float impact_stripe_blend(vec2 ground_at) {
	vec2 d = ground_at - impact_stripe_focus.xy;
	float r2 = dot(d, d) * impact_stripe_focus.z;
	return impact_stripe_focus.w * (1.0 - smoothstep(0.12, 1.0, r2));
}
