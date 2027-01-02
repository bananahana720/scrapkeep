shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
varying float left;
varying float along;
varying flat float off_glass;
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	left = INSTANCE_CUSTOM.x;
	off_glass = INSTANCE_CUSTOM.z;
	along = UV.y;
	vec3 way = MODEL_MATRIX[2].xyz;
	vec3 at = MODEL_MATRIX[3].xyz + way * (UV.y - 0.5);
	vec3 across = normalize(cross(way, INV_VIEW_MATRIX[3].xyz - at));
	float pixel = 2.0 * max(-(VIEW_MATRIX * vec4(at, 1.0)).z, 0.05) / (VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]));
	at += across * (UV.x - 0.5) * max(length(MODEL_MATRIX[0].xyz), INSTANCE_CUSTOM.y * pixel);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = at;
}
void fragment() {
	float gone = (1.0 - left) * 0.9;
	ALBEDO = COLOR.rgb;
	float clear = shot_coverage(VERTEX, horde_ball_view);
	// A line from over the ball keeps off its glass altogether.
	clear = mix(clear, smoothstep(0.4, 1.0, clear), off_glass);
	ALPHA = COLOR.a * smoothstep(gone - 0.35, gone + 0.25, along) * clear;
}
