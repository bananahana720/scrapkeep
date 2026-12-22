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

// Metres from the rim outward, and metres along it, for the opening `at` lies nearest to.
vec2 window_rim(vec3 world, vec2 at, float edge) {
	mat4 seat = window_count > 1 && distance((window_b * vec4(world, 1.0)).xy, at) < 0.001 ? window_b : window_a;
	vec2 span = 1.0 / vec2(length(vec3(seat[0].x, seat[1].x, seat[2].x)), length(vec3(seat[0].y, seat[1].y, seat[2].y)));
	vec2 slope = at * at * at / (edge * edge * edge) / span;
	vec2 metres = at * span;
	return vec2((edge - 1.0) / max(length(slope), 0.001), abs(slope.x) > abs(slope.y) ? metres.y : metres.x);
}
