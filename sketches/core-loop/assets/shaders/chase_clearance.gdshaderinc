// Fade the foreground only. Project onto the actual eye-to-pod segment so
// banking, shoulder aim and the boss dolly need no screen-centre assumption.
global uniform vec4 horde_sight_ball;
// A bowl the ball rides in: its centre and flat radius, then how fast the bank
// rises (height = rise * run * run). Zero means there is no bowl.
global uniform vec4 bowl_ground;
global uniform float bowl_rise;

// The ground of the bowl, with the paint and the slag on it. An eye above an
// upward curve always sees the ball, so opening it shows only what lies beneath.
bool chase_ground(vec3 chase_eye, mat4 chase_view) {
	if (bowl_ground.w <= 0.0) {
		return false;
	}
	vec3 chase_at = transpose(mat3(chase_view)) * (chase_eye - chase_view[3].xyz) - bowl_ground.xyz;
	float chase_run = max(length(chase_at.xz) - bowl_ground.w, 0.0);
	return abs(chase_at.y - bowl_rise * chase_run * chase_run - 0.15) < 0.55;
}

float chase_coverage(vec3 chase_eye, mat4 chase_view) {
	vec3 chase_ball = (chase_view * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	if (horde_sight_ball.w <= 0.0 || chase_ball.z >= -0.1 || chase_eye.z <= chase_ball.z) {
		return 1.0;
	}
	if (chase_ground(chase_eye, chase_view)) {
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
	return mix(1.0, chase_visible, smoothstep(-0.95, -0.45, chase_height));
}

bool chase_cut(vec3 chase_eye, mat4 chase_view, vec2 chase_pixel) {
	float chase_opacity = chase_coverage(chase_eye, chase_view);
	return chase_opacity < 1.0 && chase_opacity <= fract(52.982 * fract(dot(chase_pixel, vec2(0.06711, 0.00584))));
}
