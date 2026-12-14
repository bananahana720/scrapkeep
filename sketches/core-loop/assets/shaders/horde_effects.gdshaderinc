// The pilot is visible through the open cage, so even particles behind the
// ball need to clear its projected rim. Keep all of the accent on the outside.
global uniform vec4 horde_sight_ball;
global uniform bool horde_clear_effects;
varying flat vec3 horde_ball_view;

float horde_coverage(vec3 eye_pos, vec3 centre) {
	if (!horde_clear_effects || horde_sight_ball.w <= 0.0 || centre.z >= 0.0) {
		return 1.0;
	}
	vec3 across = centre - eye_pos * (dot(centre, eye_pos) / max(dot(eye_pos, eye_pos), 0.0001));
	float r2 = horde_sight_ball.w * horde_sight_ball.w;
	return smoothstep(r2, r2 * 1.85, dot(across, across));
}
