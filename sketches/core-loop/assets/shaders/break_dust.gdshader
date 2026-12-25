shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// Soft, lit, rolling dust cloud for heavy breakables (same visual grammar as site_markers.gdshader).
// Follows the merged clear view (horde_effects.gdshaderinc) so dust never covers the ball or pilot.
#include "res://assets/shaders/horde_effects.gdshaderinc"

// On: the view is kept clear round the ball. Off: each cloud keeps a hole that wide in its own middle, so one narrower
// than the ball does not show at all. The dust of broken things was judged by eye with it off.
uniform bool clear_ball = false;
// On: many clouds in one draw. Each brings its own progress, seed and alpha as INSTANCE_CUSTOM.xyz and its tint as COLOR,
// and brings its own fading in and out. None is drawn close to the lens.
uniform bool many = false;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
// So far before the ground or a wall a cloud begins to give way, so it never ends in a straight line there.
const float SOFT_M = 1.6;

instance uniform float progress = 0.0;
instance uniform vec4 cloud_tint : source_color = vec4(0.76, 0.72, 0.65, 1.0);
instance uniform float seed = 0.0;
instance uniform float alpha_scale = 0.85;

varying vec3 puff_view;
varying vec3 puff_center_view;
varying flat vec4 own;
varying flat vec3 own_tint;

float _hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float _noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(_hash(i), _hash(i + vec2(1.0, 0.0)), u.x),
		mix(_hash(i + vec2(0.0, 1.0)), _hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	own = many ? vec4(INSTANCE_CUSTOM.xyz, 1.0) : vec4(progress, seed, alpha_scale, 0.0);
	own_tint = many ? COLOR.rgb : cloud_tint.rgb;
	// Camera-facing billboard preserving instance scale.
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(normalize(INV_VIEW_MATRIX[0].xyz) * sx, 0.0),
		vec4(normalize(INV_VIEW_MATRIX[1].xyz) * sy, 0.0),
		vec4(normalize(INV_VIEW_MATRIX[2].xyz) * sx, 0.0),
		MODEL_MATRIX[3]
	);
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	puff_center_view = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	puff_view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r >= 1.0) {
		discard;
	}
	float t = own.x;
	// Rolling upward swirl driven by progress and per-puff seed.
	vec2 np = p * 2.1 + vec2(own.y * 19.0, -t * 1.45 + own.y * 11.0);
	float wisp = _noise(np) * 0.62 + _noise(np * 2.35 + 7.3) * 0.38;
	float edge = r + (wisp - 0.5) * 0.48;
	float body = 1.0 - smoothstep(0.28, 0.94, edge);
	// Soft outer fade so quad corners never clip.
	body *= 1.0 - smoothstep(0.68, 0.98, r);
	// One-sided sunlit shading + cool dark rim matching the chimney smoke plumes.
	float side = smoothstep(-0.85, 0.85, p.x * 0.6 - p.y * 0.75 + (wisp - 0.5) * 0.45);
	float rim = smoothstep(0.32, 0.92, edge);
	vec3 col = own_tint * mix(0.64, 1.08, side * 0.72 + wisp * 0.28) * mix(1.0, 0.68, rim);
	// Fast puff-in, long rolling fade-out.
	float env = many ? 1.0 : smoothstep(0.0, 0.09, t) * pow(1.0 - clamp(t, 0.0, 1.0), 1.45);
	// Respect clear view around the ball and pilot.
	float clear_k = horde_coverage(puff_view, clear_ball ? horde_ball_view : puff_center_view);
	// Also gently fade puffs that sit directly between camera and ball.
	float front_fade = many ? smoothstep(9.0, 24.0, -puff_view.z) : smoothstep(1.2, 3.0, -puff_view.z);
	vec4 there = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(scene_depth, SCREEN_UV).r, 1.0);
	float soft = smoothstep(0.0, SOFT_M, puff_view.z - there.z / there.w);
	ALPHA = clamp(body * env * own.z * clear_k * front_fade * soft, 0.0, 0.88);
	ALBEDO = col;
}
