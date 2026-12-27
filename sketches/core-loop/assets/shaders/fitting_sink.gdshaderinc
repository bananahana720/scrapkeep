// Whatever stands on the rolling shell sinks into it before it reaches the window, so that the window never cuts a piece
// in two. The ball's centre is the model's own origin, and a piece is down by the time it faces the eye this squarely.
// No deeper than just under the plating, or it would show again from inside, past the edge of the window.
const float SUNK_AT = 0.56;
const float SUNK_RADIUS = 0.925;

float fitting_sunk(vec3 vertex, vec3 eye_from_centre, float sink_from) {
	return smoothstep(sink_from, SUNK_AT, dot(normalize(vertex), normalize(eye_from_centre)));
}

vec3 sink_fitting(vec3 vertex, vec3 eye_from_centre, float sink_from) {
	float sunk = fitting_sunk(vertex, eye_from_centre, sink_from);
	return vertex * mix(1.0, min(1.0, SUNK_RADIUS / length(vertex)), sunk);
}
