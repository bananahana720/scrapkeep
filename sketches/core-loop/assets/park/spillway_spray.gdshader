shader_type spatial;
#include "res://assets/shaders/chase_clearance.gdshaderinc"
render_mode cull_disabled, depth_draw_never;

global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

void fragment() {
	vec2 puff = (UV - vec2(0.5, 0.45)) * 2.0;
	float edge = length(puff);
	float distance_m = length(VERTEX);
	// Vertex alpha carries signed height above the baked shelf, from -8 to 8 m.
	// Skip the two noise reads where even a fully dense wisp cannot clear it.
	float clearance = (COLOR.a - 0.5) * 16.0;
	if (chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy) || edge >= 0.98 || distance_m <= 6.0 || clearance + 0.78 * (1.0 - 0.52) <= 0.0) {
		discard;
	}
	float t = TIME * water_flow_scale * (0.44 + 0.19 * COLOR.b);
	vec2 drift = vec2(t * 0.32, t);
	vec3 curls = texture(erosion, UV * vec2(0.82, 0.53) - drift * 0.51 + COLOR.r).rgb;
	vec3 air = texture(erosion, UV * vec2(1.7, 0.86) - drift + 0.29 * curls.r).rgb;
	float density = 0.65 * curls.r + 0.35 * air.g;
	// Soft depth-intersection fade prevents mist planes from clipping hard against wet rocks.
	float raw_z = texture(scene_depth, SCREEN_UV).r;
	float soft_depth = 1.0;
	if (raw_z > 0.00001) {
		vec4 view_p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_z, 1.0);
		float scene_dist = -view_p.z / max(view_p.w, 0.00001);
		soft_depth = smoothstep(0.0, 4.2, scene_dist + VERTEX.z);
	}
	float billow = 0.48 * curls.g + 0.52 * air.r;
	float fringe = 1.0 - smoothstep(0.14, 0.98, edge + 0.72 * (0.51 - billow));
	float core = 1.0 - smoothstep(0.02, 0.72, length(puff * vec2(1.12, 0.94) + vec2(0.0, 0.18)));
	float shape = (1.0 - smoothstep(0.57, 0.89, edge)) * (fringe + core * 0.52);
	// Several veils can pass between the chase camera and the rider at once.
	float near_fade = smoothstep(8.0, 20.0, distance_m);
	float lift = smoothstep(0.0, 1.25, clearance + 0.82 * (density - 0.50));
	ALBEDO = mix(vec3(0.53, 0.60, 0.62), vec3(1.85, 1.83, 1.72), density);
	NORMAL = VIEW_MATRIX[1].xyz;
	BACKLIGHT = ALBEDO * 0.65;
	ROUGHNESS = 0.93;
	ALPHA = min(0.74, shape * smoothstep(0.08, 0.61, density + 0.18 * core) * COLOR.g * 1.65) * near_fade * lift * soft_depth;
}
