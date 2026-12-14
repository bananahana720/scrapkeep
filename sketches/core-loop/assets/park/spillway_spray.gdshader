shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;

void fragment() {
	vec2 puff = (UV - vec2(0.5, 0.45)) * 2.0;
	float edge = length(puff);
	float distance_m = length(VERTEX);
	// Vertex alpha carries signed height above the baked shelf, from -8 to 8 m.
	// Skip the two noise reads where even a fully dense wisp cannot clear it.
	float clearance = (COLOR.a - 0.5) * 16.0;
	if (edge >= 0.98 || distance_m <= 6.0 || clearance + 0.78 * (1.0 - 0.52) <= 0.0) {
		discard;
	}
	float t = TIME * water_flow_scale * (0.44 + 0.19 * COLOR.b);
	vec2 drift = vec2(t * 0.32, t);
	vec3 curls = texture(erosion, UV * vec2(0.82, 0.53) - drift * 0.51 + COLOR.r).rgb;
	vec3 air = texture(erosion, UV * vec2(1.7, 0.86) - drift + 0.29 * curls.r).rgb;
	float density = 0.65 * curls.r + 0.35 * air.g;
	// White impact core and detached wisps stretched sideways by the updraft.
	float billow = 0.48 * curls.g + 0.52 * air.r;
	float fringe = 1.0 - smoothstep(0.14, 0.98, edge + 0.76 * (0.52 - billow));
	float core = 1.0 - smoothstep(0.02, 0.67, length(puff * vec2(1.2, 0.96) + vec2(0.0, 0.21)));
	float shape = (1.0 - smoothstep(0.81, 0.98, edge)) * (fringe + core * 0.45);
	// Several veils can pass between the chase camera and the rider at once.
	float near_fade = smoothstep(6.0, 19.0, distance_m);
	float lift = smoothstep(0.0, 1.26, clearance + 0.78 * (density - 0.52));
	ALBEDO = mix(vec3(0.24, 0.49, 0.56), vec3(1.14, 1.28, 1.31), min(1.0, density + 0.31 * core));
	ALPHA = min(1.0, shape * smoothstep(0.12, 0.63, density + 0.13 * core) * COLOR.g) * near_fade * lift;
}
