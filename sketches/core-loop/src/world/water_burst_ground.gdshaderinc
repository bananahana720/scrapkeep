// How high the ground lies round a burst, over or under its middle: eight points half way out, then eight at its rim.
uniform float ground_m[16];

float ground_at(float turns, float share) {
	float at = fract(turns) * 8.0;
	int here = int(at) % 8;
	int next = (here + 1) % 8;
	float inner = mix(ground_m[here], ground_m[next], fract(at));
	float outer = mix(ground_m[here + 8], ground_m[next + 8], fract(at));
	return share < 0.5 ? inner * share * 2.0 : mix(inner, outer, share * 2.0 - 1.0);
}
