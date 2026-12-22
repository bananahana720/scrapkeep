// Fade the foreground only. Project onto the actual eye-to-pod segment so
// banking, shoulder aim and the boss dolly need no screen-centre assumption.
global uniform vec4 horde_sight_ball;

float chase_coverage(vec3 chase_eye, mat4 chase_view) {
	vec3 chase_ball = (chase_view * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	if (horde_sight_ball.w <= 0.0 || chase_ball.z >= -0.1 || chase_eye.z <= chase_ball.z) {
		return 1.0;
	}
	// Preserve the deck under the pilot, including the warning paint on it.
	float chase_height = dot(chase_eye - chase_ball, chase_view[1].xyz);
	float chase_fraction = chase_eye.z / chase_ball.z;
	float chase_radius = length(chase_eye.xy - chase_ball.xy * chase_fraction);
	float chase_lens = smoothstep(0.85, 2.6, -chase_eye.z);
	// Open the whole near field, tapering to the silhouette at the ball.
	float chase_aperture = mix(3.8, 1.18 * horde_sight_ball.w, chase_fraction);
	float chase_edge = smoothstep(chase_aperture, chase_aperture + 1.35, chase_radius);
	float chase_visible = chase_lens * mix(chase_edge, 1.0, smoothstep(0.88, 1.0, chase_fraction));
	// Ground that climbs towards the eye still lies well under the line of sight, so what counts as deck climbs too.
	float chase_deck = -0.95 + 0.6 * max(0.95 - dot(chase_ball, chase_view[1].xyz), 0.0) * (1.0 - chase_fraction);
	return mix(1.0, chase_visible, smoothstep(chase_deck, chase_deck + 0.5, chase_height));
}

bool chase_cut(vec3 chase_eye, mat4 chase_view, vec2 chase_pixel) {
	float chase_opacity = chase_coverage(chase_eye, chase_view);
	return chase_opacity < 1.0 && chase_opacity <= fract(52.982 * fract(dot(chase_pixel, vec2(0.06711, 0.00584))));
}

// The same for a surface that balls ride on. A face hides only what lies behind it, so a floor or a bank with the
// ball in front of it stays whole, however steep. `normal` is the face's own, towards the eye.
bool chase_cut_ridden(vec3 chase_eye, vec3 normal, mat4 chase_view, vec2 chase_pixel) {
	vec3 chase_ball = (chase_view * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	return dot(chase_ball - chase_eye, normal) < 0.4 * horde_sight_ball.w && chase_cut(chase_eye, chase_view, chase_pixel);
}
