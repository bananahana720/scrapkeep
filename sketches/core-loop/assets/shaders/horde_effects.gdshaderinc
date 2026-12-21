// The pilot is visible through the open cage, so even particles behind the
// ball need to clear its projected rim. Keep all of the accent on the outside.
global uniform vec4 horde_sight_ball;
global uniform bool horde_clear_effects;
varying flat vec3 horde_ball_view;

float rim_coverage(vec3 eye_pos, vec3 centre, float radius) {
	vec3 across = centre - eye_pos * (dot(centre, eye_pos) / max(dot(eye_pos, eye_pos), 0.0001));
	float r2 = radius * radius;
	return smoothstep(r2, r2 * 1.85, dot(across, across));
}

float horde_coverage(vec3 eye_pos, vec3 centre) {
	if (!horde_clear_effects || horde_sight_ball.w <= 0.0 || centre.z >= 0.0) {
		return 1.0;
	}
	return rim_coverage(eye_pos, centre, horde_sight_ball.w);
}

// Friendly fire and badges can pass behind the eye as the ball rolls.
// Keep the last metres and the ground around the shell clear.
float friendly_coverage(vec3 eye_pos, vec3 centre) {
	if (!horde_clear_effects || horde_sight_ball.w <= 0.0 || centre.z >= 0.0) {
		return 1.0;
	}
	return smoothstep(2.5, 5.0, -eye_pos.z) * rim_coverage(eye_pos, centre, horde_sight_ball.w * 1.18);
}
