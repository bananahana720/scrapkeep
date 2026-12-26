shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, skip_vertex_transform;
global uniform vec4 horde_sight_ball;
varying flat vec3 ball_view;

void vertex() {
	ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	if (dot(UV, UV) > 0.0 && horde_sight_ball.w > 0.0) {
		// The rim chevron carries its ground-plane offsets in UV. Keep its
		// bearing and size even when the floor is edge-on to the camera.
		vec2 right = normalize(INV_VIEW_MATRIX[0].xz);
		vec2 ahead = vec2(right.y, -right.x);
		VERTEX = ball_view + vec3(dot(UV, right), dot(UV, ahead), 0.0) * horde_sight_ball.w;
	} else {
		VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	}
}

void fragment() {
	vec3 across = ball_view - VIEW * dot(ball_view, VIEW);
	float r2 = horde_sight_ball.w * horde_sight_ball.w;
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * (r2 > 0.0 ? smoothstep(1.69 * r2, 2.56 * r2, dot(across, across)) : 1.0);
}
