// Fade the foreground only. Project onto the actual eye-to-pod segment so
// banking, shoulder aim and the boss dolly need no screen-centre assumption.
global uniform vec4 horde_sight_ball;
// A bowl the ball rides in: its centre and flat radius, then how fast the bank
// rises (height = rise * run * run). Zero means there is no bowl.
global uniform vec4 bowl_ground;
global uniform float bowl_rise;
// The bowl's lip: its centre at lip height, then its radius.
global uniform vec4 bowl_rim;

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

// How far inside the lip a paint still counts as part of the rim. A shader may ask for more before it includes this.
#ifndef CHASE_LIP_INSET
#define CHASE_LIP_INSET 0.4
#endif

// With the eye outside the lip, a hole is not enough: it would look through a wall, a yard deck and
// the back of a stand. All of that opens up to the ball, and the wall wherever its outer face shows.
// What lies below the line of sight stays.
float chase_beyond_lip(vec3 chase_eye, mat4 chase_view, vec3 chase_ball) {
	if (bowl_rim.w <= 0.0) {
		return 0.0;
	}
	mat3 chase_turn = transpose(mat3(chase_view));
	vec3 chase_lens = chase_turn * -chase_view[3].xyz - bowl_rim.xyz;
	float chase_out = smoothstep(bowl_rim.w - 0.3, bowl_rim.w + 0.7, length(chase_lens.xz));
	vec3 chase_at = chase_turn * (chase_eye - chase_view[3].xyz) - bowl_rim.xyz;
	if (chase_out <= 0.0 || chase_at.y < 0.1 || length(chase_at.xz) < bowl_rim.w - CHASE_LIP_INSET) {
		return 0.0;
	}
	float chase_share = chase_eye.z / chase_ball.z;
	float chase_over = dot(chase_eye - chase_ball * chase_share, chase_view[1].xyz);
	float chase_outer = smoothstep(-0.6, 0.6, dot(normalize(chase_at.xz), chase_lens.xz - chase_at.xz));
	float chase_open = max(1.0 - smoothstep(0.88, 1.0, chase_share), chase_outer);
	return chase_out * smoothstep(-1.4, -0.8, chase_over) * chase_open;
}

float chase_coverage(vec3 chase_eye, mat4 chase_view) {
	vec3 chase_ball = (chase_view * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	if (horde_sight_ball.w <= 0.0 || chase_ball.z >= -0.1) {
		return 1.0;
	}
	float chase_kept = 1.0 - chase_beyond_lip(chase_eye, chase_view, chase_ball);
	if (chase_eye.z <= chase_ball.z) {
		return chase_kept;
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
	// Ground that climbs towards the eye still lies well under the line of sight, so what counts as deck climbs too.
	float chase_deck = -0.95 + 0.6 * max(0.95 - dot(chase_ball, chase_view[1].xyz), 0.0) * (1.0 - chase_fraction);
	// An eye well under the ball looks up at it, and a wall on that line opens too. Ground the ball climbs faces up or has
	// the ball before it, and it stays whole.
	float chase_under = dot(chase_ball, chase_view[1].xyz);
	vec3 chase_face = cross(dFdx(chase_eye), dFdy(chase_eye));
	chase_face *= (dot(chase_face, chase_eye) > 0.0 ? -1.0 : 1.0) / max(length(chase_face), 0.000001);
	float chase_wall = (1.0 - smoothstep(0.35, 0.5, dot(chase_face, chase_view[1].xyz)))
			* (1.0 - smoothstep(0.4, 0.6, dot(chase_ball - chase_eye, chase_face)));
	chase_deck -= chase_under * (1.0 - chase_fraction) * smoothstep(0.7, 0.95, chase_under) * chase_wall;
	chase_visible = mix(1.0, chase_visible, smoothstep(chase_deck, chase_deck + 0.5, chase_height));
	return min(chase_visible, chase_kept);
}

bool chase_cut(vec3 chase_eye, mat4 chase_view, vec2 chase_pixel) {
	float chase_opacity = chase_coverage(chase_eye, chase_view);
	return chase_opacity < 1.0 && chase_opacity <= fract(52.982 * fract(dot(chase_pixel, vec2(0.06711, 0.00584))));
}

// How much of the ball's own outline on the screen this point covers, with a small edge round it: 0 beside the ball or behind it.
float chase_hides(vec3 chase_eye, vec3 chase_ball, float chase_size) {
	if (chase_size <= 0.0 || chase_ball.z >= -0.1 || chase_eye.z <= chase_ball.z) {
		return 0.0;
	}
	float chase_share = chase_eye.z / chase_ball.z;
	float chase_aside = length(chase_eye.xy / chase_share - chase_ball.xy);
	return (1.0 - smoothstep(1.18 * chase_size, 1.5 * chase_size, chase_aside)) * (1.0 - smoothstep(0.88, 1.0, chase_share));
}

// The red paint of a coming blow opens only where it covers the ball itself. The wide opening near the lens is for iron:
// paint that went with it would leave the blow without its warning. A face hides only what lies behind it, so paint with the
// ball before it stays whole altogether.
float chase_warning(vec3 chase_eye, mat4 chase_view) {
	vec3 chase_ball = (chase_view * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	vec3 chase_face = cross(dFdx(chase_eye), dFdy(chase_eye));
	chase_face *= (dot(chase_face, chase_eye) > 0.0 ? -1.0 : 1.0) / max(length(chase_face), 0.000001);
	float chase_before = smoothstep(0.1, 0.5, dot(chase_ball - chase_eye, chase_face) / max(horde_sight_ball.w, 0.01));
	return max(1.0 - chase_hides(chase_eye, chase_ball, horde_sight_ball.w), chase_before);
}

// The same for a surface that balls ride on. A face hides only what lies behind it, so a floor or a bank with the
// ball in front of it stays whole, however steep. `normal` is the face's own, towards the eye.
bool chase_cut_ridden(vec3 chase_eye, vec3 normal, mat4 chase_view, vec2 chase_pixel) {
	vec3 chase_ball = (chase_view * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	return dot(chase_ball - chase_eye, normal) < 0.4 * horde_sight_ball.w && chase_cut(chase_eye, chase_view, chase_pixel);
}

// Where any cut above may drop a pixel in a park. What lies under a surface that opens has to be drawn there, and only the
// distance decides it: two surfaces that each ask by their own face disagree at the edges, and the empty world shows there.
// The metres behind the ball are for a flat look, which meets the lower surface later than the upper one.
bool chase_may_open(vec3 chase_eye, mat4 chase_view) {
	float chase_ball_z = (chase_view * vec4(horde_sight_ball.xyz, 1.0)).z;
	return horde_sight_ball.w > 0.0 && chase_eye.z > chase_ball_z - 12.0;
}
