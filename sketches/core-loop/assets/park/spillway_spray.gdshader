shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;

void fragment() {
	float t = TIME * water_flow_scale * (0.44 + 0.19 * COLOR.b);
	vec2 drift = vec2(t * 0.32, t);
	vec2 puff = (UV - vec2(0.5, 0.45)) * 2.0;
	vec3 curls = texture(erosion, UV * vec2(0.82, 0.53) - drift * 0.51 + COLOR.r).rgb;
	vec3 air = texture(erosion, UV * vec2(1.7, 0.86) - drift + 0.29 * curls.r).rgb;
	float density = 0.65 * curls.r + 0.35 * air.g;
	float fringe = 1.0 - smoothstep(0.12, 1.0, length(puff) + 0.4 * (0.5 - density));
	float near_fade = smoothstep(2.0, 8.0, length(VERTEX));
	// Vertex alpha carries signed height above the baked shelf, from -8 to 8 m.
	float clearance = (COLOR.a - 0.5) * 16.0;
	float lift = smoothstep(0.0, 1.26, clearance + 0.78 * (density - 0.52));
	ALBEDO = mix(vec3(0.21, 0.55, 0.59), vec3(1.1, 1.32, 1.35), density);
	ALPHA = fringe * smoothstep(0.13, 0.62, density) * COLOR.g * near_fade * lift;
}
