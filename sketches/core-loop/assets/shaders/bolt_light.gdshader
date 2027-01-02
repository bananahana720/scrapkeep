shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	vec3 at = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float tall = 2.0 * max(-at.z, 0.05) / abs(PROJECTION_MATRIX[1][1]);
	vec2 flat_size = vec2(1.0, 0.36) * max(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz) * tall);
	// It leans away from the ball, so the ball does not cut it in half.
	vec2 away = at.xy - horde_ball_view.xy * (at.z / min(horde_ball_view.z, -0.05));
	at.xy += (length(away) > 0.001 ? normalize(away) : vec2(0.0)) * flat_size * 0.6;
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = at + vec3((UV.x - 0.5) * 2.0 * flat_size.x, (0.5 - UV.y) * 2.0 * flat_size.y, 0.0);
}
void fragment() {
	vec2 p = abs(vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), 0.45 * (1.0 - smoothstep(0.0, 0.7, length(p))));
	ALPHA = COLOR.a * step(sqrt(p.x) * 0.35 + p.x * 0.65 + p.y, 1.0) * shot_coverage(VERTEX, horde_ball_view);
}
