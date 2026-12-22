// Openings through a water tube's wall and the rock over it. Each matrix takes a world point into
// the opening's own axes: x and y run from -1 to 1 across it, z is metres outward.
uniform mat4 window_a = mat4(0.0);
uniform mat4 window_b = mat4(0.0);
uniform int window_count = 0;

// How far out from the middle of the nearest opening: under 1 is inside it.
float window_edge(vec3 world, out vec2 at) {
	float least = 9.0;
	at = vec2(9.0);
	for (int i = 0; i < window_count; i++) {
		vec3 q = ((i == 0 ? window_a : window_b) * vec4(world, 1.0)).xyz;
		if (q.z < -5.0) {
			continue;
		}
		vec2 p = q.xy * q.xy;
		float edge = sqrt(sqrt(dot(p * p, vec2(1.0))));
		if (edge < least) {
			least = edge;
			at = q.xy;
		}
	}
	return least;
}

// The iron bars that hold the glass.
bool window_bar(vec2 at) {
	vec2 bar = abs(fract(at * vec2(1.5, 1.0) + vec2(0.5, 0.0)) - 0.5);
	return min(bar.x, bar.y * 0.55) < 0.022;
}
