shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha = 1.0;
uniform float size_m = 1.3;
uniform float least = 0.065;
uniform float age = 0.0;
uniform float pull = 3.0;
uniform vec3 ball_world = vec3(0.0, -1000000.0, 0.0);
uniform float ball_m = 1.32;

void vertex() {
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float screen_m = 2.0 * max(0.01, -centre.z) / abs(PROJECTION_MATRIX[1][1]);
	float half_m = 0.5 * max(size_m, least * screen_m);
	vec3 ball = (VIEW_MATRIX * vec4(ball_world, 1.0)).xyz;
	if (ball.z < 0.0 && centre.z < 0.0) {
		// A place struck behind the ball on the screen is shown just above it: never over ball or pilot.
		float scale = centre.z / ball.z;
		float off = centre.x - ball.x * scale;
		float keep = ball_m * scale + half_m;
		if (length(centre.xy - ball.xy * scale) < keep) {
			centre.y = ball.y * scale + sqrt(max(0.0, keep * keep - off * off));
		}
	}
	// Drawn toward the eye along its own ray, so the machine it sits on does not cut it.
	float near = 1.0 - min(0.5, pull / max(0.01, -centre.z));
	POSITION = PROJECTION_MATRIX * vec4((centre + vec3(VERTEX.xy * 2.0 * half_m, 0.0)) * near, 1.0);
}

// Seven flecks: the angle each leaves at and how far it gets. They fly out of the point struck and drop, as metal
// thrown off a plate does; nothing stands still long enough to read as a drawn sign.
const vec2 FLECK[7] = vec2[](vec2(0.2, 0.95), vec2(1.1, 0.55), vec2(2.3, 0.85), vec2(3.4, 0.6), vec2(4.1, 0.9),
		vec2(4.9, 0.7), vec2(5.6, 0.8));

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	// The hot point the flecks leave, gone by the middle of the mark's life.
	bool hot = length(p) < 0.26 * (1.0 - 2.0 * age);
	bool lit = hot;
	for (int i = 0; i < 7; i++) {
		vec2 along = vec2(cos(FLECK[i].x), sin(FLECK[i].x));
		vec2 from = p - along * FLECK[i].y * (0.3 + 0.6 * sqrt(age)) - vec2(0.0, 0.3 * age * age);
		float at = dot(from, along);
		float side = abs(from.x * along.y - from.y * along.x);
		lit = lit || (abs(at) < 0.17 && side < 0.085);
	}
	if (!lit) {
		discard;
	}
	ALBEDO = tint.rgb * (hot ? 2.2 : 1.5);
	ALPHA = alpha;
}
