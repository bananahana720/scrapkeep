shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
varying flat vec2 state;
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	state = INSTANCE_CUSTOM.xy;
	vec3 at = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float tall = 2.0 * max(-at.z, 0.05) / abs(PROJECTION_MATRIX[1][1]);
	float half_size = length(MODEL_MATRIX[1].xyz) * tall;
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = at + vec3((UV.x - 0.5) * 2.0 * half_size, (0.5 - UV.y) * 2.0 * half_size, 0.0);
}
float mark(vec2 p, float turn, float gone, float rim) {
	p = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p;
	p = abs(p);
	p = p.x > p.y ? p : p.yx;
	float inner = mix(0.3, 0.62, gone);
	float edge = 0.09 * (1.0 - smoothstep(inner, 1.0, p.x) * 0.7);
	return step(inner - rim, p.x) * step(p.x, inner + 0.3 + rim) * step(p.y, edge + rim);
}
void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0;
	float gone = 1.0 - (1.0 - state.x) * (1.0 - state.x);
	float on = max(mark(p, 0.7854, gone, 0.0), state.y * mark(p, 0.0, gone, 0.0));
	float ink = max(mark(p, 0.7854, gone, 0.055), state.y * mark(p, 0.0, gone, 0.055));
	ALBEDO = COLOR.rgb * on;
	ALPHA = COLOR.a * ink * (1.0 - smoothstep(0.55, 1.0, state.x)) * shot_coverage(VERTEX, horde_ball_view);
}
