shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// World 2 Sinkhole (`bore`) speed strip: molten rock cooled into black obsidian lava glass.
// UV.x = 0 (inner edge next to hot middle) .. 1 (outer rock edge)
// UV.y = continuous arc-length distance along the tube chain in metres
// UV2.x = distance in metres to nearest outer edge or chain end (for soft rock fade)
// UV2.y = half-length of chain in metres

float _hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float _noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(_hash2(i), _hash2(i + vec2(1.0, 0.0)), f.x),
		mix(_hash2(i + vec2(0.0, 1.0)), _hash2(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	float across = clamp(UV.x, 0.0, 1.0);
	float along = UV.y;
	float edge_m = UV2.x;

	// Smooth cooled-magma edge taper into surrounding basalt rock
	float edge_n = _noise(vec2(along * 0.28, across * 2.4)) * 0.40 + _noise(vec2(along * 0.95, across * 6.0)) * 0.22;
	float cut = edge_m - (edge_n - 0.30) * 0.55;
	if (cut < 0.03) {
		discard;
	}
	float fade = smoothstep(0.03, 0.58, cut);

	// Sweeping pahoehoe lava flow ribs that curve/lean forward in the direction of travel (+along).
	// Center of the flow drags faster than the cooled edges -> arched ropy ripples reading "this way, fast"!
	float edge_drag = pow(abs(across - 0.5) * 2.0, 1.45);
	float flow_phase = along - edge_drag * 3.4;

	// Long unbroken obsidian flow threads swept gently inward/forward along the tube
	float sway = 0.022 * sin(flow_phase * 0.14 + across * 3.8) + 0.010 * (_noise(vec2(along * 0.20, across * 3.2)) - 0.5);
	float t1 = abs(fract((across + sway) * 6.0) - 0.5);
	float t2 = abs(fract((across - sway * 0.65) * 16.0 + 0.27) - 0.5);
	float ridge = 1.0 - smoothstep(0.028, 0.115, t1);
	float fine_rib = 1.0 - smoothstep(0.04, 0.16, t2);
	float groove = 1.0 - smoothstep(0.36, 0.50, t1);

	// Continuous ropy lava-glass crests curving forward every ~4.6 m (replaces chalk X marks!)
	float rope_f = fract(flow_phase / 4.6);
	float rope_crest = (1.0 - smoothstep(0.06, 0.22, abs(rope_f - 0.38))) * smoothstep(0.0, 0.24, across) * (1.0 - smoothstep(0.76, 1.0, across));
	float rope_trough = (1.0 - smoothstep(0.08, 0.26, abs(rope_f - 0.72))) * smoothstep(0.04, 0.26, across) * (1.0 - smoothstep(0.74, 0.96, across));

	// Sparse elongated glassy bubbles dragged into streaks between threads (aligned with travel!)
	float lane = floor((across + sway) * 6.0);
	float lane_off = _hash2(vec2(lane, 17.3)) * 6.2;
	float cell_y = fract((flow_phase + lane_off) / 6.2);
	float cy_sym = abs(cell_y - 0.5) * 2.0;
	float cell_x = abs(fract((across + sway) * 6.0) - 0.5) * 2.0;
	float spindle_d = length(vec2(cell_x * 2.6, cy_sym * 1.1));
	float bubble_pit = 1.0 - smoothstep(0.0, 0.52, spindle_d);
	float side_glint = (1.0 - smoothstep(0.40, 0.66, spindle_d)) * smoothstep(0.24, 0.42, spindle_d) * smoothstep(0.2, 0.8, cell_x * 1.6);

	// Warm molten ember line along inner edge next to the hot middle (UV.x near 0.0)
	float ember_core = 1.0 - smoothstep(0.015, 0.16, across + (edge_n - 0.34) * 0.06);
	float ember_crust = 1.0 - smoothstep(0.08, 0.28, across + (edge_n - 0.34) * 0.08);
	float ember_flicker = 0.82 + 0.18 * _noise(vec2(along * 0.42 - TIME * 1.2, TIME * 0.5));
	float ember = ember_core * ember_flicker;

	// Deep volcanic black glass with cool blue-slate specular ridges and warm molten inner lip
	vec3 obsidian = vec3(0.018, 0.022, 0.030);
	vec3 glass_ridge = vec3(0.11, 0.15, 0.21);
	vec3 glass_glint = vec3(0.24, 0.33, 0.43);
	vec3 ember_hot = vec3(1.00, 0.38, 0.07);
	vec3 ember_dim = vec3(0.46, 0.11, 0.02);

	vec3 col = obsidian;
	col = mix(col, glass_ridge, ridge * 0.66 + fine_rib * 0.26);
	col = mix(col, glass_glint, rope_crest * 0.64 + side_glint * 0.55);
	col *= (1.0 - groove * 0.34 - rope_trough * 0.38 - bubble_pit * 0.55);
	col = mix(col, ember_dim, ember_crust * 0.52);
	col = mix(col, ember_hot, ember * 0.90);

	ALBEDO = col;
	ROUGHNESS = clamp(0.10 + bubble_pit * 0.36 + rope_trough * 0.22 + groove * 0.16 - rope_crest * 0.04, 0.06, 0.65);
	SPECULAR = 0.92;
	METALLIC = 0.38;
	ALPHA = fade;
	// Subtle forward-swept glassy highlight + warm inner ember line readable in the dark Sinkhole cave
	float flow_pulse = 0.78 + 0.22 * sin(flow_phase * 0.55 - TIME * 2.6);
	EMISSION = vec3(0.044, 0.070, 0.102) * (ridge * 0.48 + fine_rib * 0.16 + rope_crest * 0.92 * flow_pulse + side_glint * 0.85) * fade
		+ ember_hot * (ember * 1.30) * fade
		+ ember_dim * (ember_crust * 0.40) * fade;
}
