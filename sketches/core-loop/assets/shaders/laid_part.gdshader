shader_type spatial;
// The plate or the jaw that a machine lays down at the ball. Its owner thins the face while it stands before the
// ball; the rim stays, so it still reads as a plate that tips. One shader at all times: nothing new is compiled
// and nothing jumps when it goes thin.

uniform vec4 base_albedo : source_color = vec4(1.0);
uniform bool use_vertex_color = true;
uniform sampler2D bake : source_color, hint_default_white;
uniform vec4 bake_place = vec4(1.0, 1.0, 0.0, 0.0);
uniform float roughness = 0.8;
// Half its size across the ground, then the width of the rim, all in metres. A lip is round, a plate is not.
uniform vec2 half_size = vec2(1.0);
uniform float rim = 0.2;
uniform bool round_rim = false;
// Underside and outer edge turn away from the sun, so they take the light that comes back off the ground.
uniform vec4 worn : source_color = vec4(0.62, 0.58, 0.52, 1.0);
uniform float ground_light = 0.3;

instance uniform float kept = 1.0;
global uniform vec4 horde_sight_ball;

varying vec3 at;
varying float down;
varying flat vec3 ball_view;

void vertex() {
	at = VERTEX;
	down = -NORMAL.y;
	ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}

void fragment() {
	vec2 out_to = abs(at.xz) / half_size;
	float inside = round_rim ? (1.0 - length(out_to)) * min(half_size.x, half_size.y) : min((1.0 - out_to.x) * half_size.x, (1.0 - out_to.y) * half_size.y);
	float edge = 1.0 - smoothstep(rim * 0.8, rim, inside);
	// Across the ball the rim goes thin with the face.
	float stays = edge;
	if (horde_sight_ball.w > 0.0 && VERTEX.z > ball_view.z) {
		vec3 offset = VERTEX - ball_view;
		vec3 across = offset - VIEW * dot(offset, VIEW);
		float radius_sq = horde_sight_ball.w * horde_sight_ball.w;
		stays *= smoothstep(radius_sq, 1.5 * radius_sq, dot(across, across));
	}
	if (!IN_SHADOW_PASS && kept < 1.0 && mix(kept, 1.0, stays) <= fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) {
		discard;
	}
	float bare = max(smoothstep(0.4, 0.8, down), round_rim ? 0.0 : edge * smoothstep(-0.5, 0.0, down));
	vec3 own = base_albedo.rgb * (use_vertex_color ? COLOR.rgb : vec3(1.0));
	// Scraped bare in streaks where it slides over the ground.
	float streak = fract(sin(floor(at.x * 9.0) * 12.99 + floor(at.z * 1.4) * 4.1) * 437.5);
	vec3 col = mix(own, mix(own * 1.6, worn.rgb, 0.55 + 0.35 * streak), bare) * texture(bake, UV2 * bake_place.xy + bake_place.zw).rgb;
	ALBEDO = col;
	ROUGHNESS = mix(roughness, 0.55, bare);
	METALLIC = 0.0;
	EMISSION = col * ground_light * bare * (0.5 - 0.5 * (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y);
}
