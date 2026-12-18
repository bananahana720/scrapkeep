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
	// Fuller sunlit billowing mist plumes that soften hard waterfall landing lines.
	float billow = 0.48 * curls.g + 0.52 * air.r;
	float fringe = 1.0 - smoothstep(0.18, 0.98, edge + 0.62 * (0.50 - billow));
	float core = 1.0 - smoothstep(0.02, 0.76, length(puff * vec2(1.05, 0.92) + vec2(0.0, 0.16)));
	float shape = (1.0 - smoothstep(0.76, 0.98, edge)) * (fringe + core * 0.68);
	// Several veils can pass between the chase camera and the rider at once.
	float near_fade = smoothstep(6.0, 19.0, distance_m);
	float lift = smoothstep(0.0, 0.95, clearance + 0.90 * (density - 0.44));
	float sun_top = clamp(1.0 - UV.y * 0.85, 0.0, 1.0);
	vec3 shadow_mist = vec3(0.28, 0.54, 0.62);
	vec3 sunlit_crest = mix(vec3(1.16, 1.30, 1.34), vec3(1.30, 1.24, 1.14), sun_top * 0.35);
	ALBEDO = mix(shadow_mist, sunlit_crest, min(1.0, density + 0.42 * core + sun_top * 0.22));
	ALPHA = min(1.0, shape * smoothstep(0.06, 0.48, density + 0.24 * core) * min(1.0, COLOR.g * 1.65)) * near_fade * lift;
}
