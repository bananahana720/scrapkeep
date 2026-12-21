shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// World 2 Sinkhole (`bore`) speed strip: molten rock cooled into black obsidian lava glass.
// UV.x = 0 (inner edge next to hot middle) .. 1 (outer rock edge)
// UV.y = distance along strip in metres (symmetric patterns only — boost works both ways!)
// UV2.x = distance in metres to nearest strip edge (for soft rock fade)
// UV2.y = half-length of strip in metres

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
	float edge_n = _noise(vec2(along * 0.32, across * 2.8)) * 0.45 + _noise(vec2(along * 1.1, across * 6.5)) * 0.25;
	float cut = edge_m - (edge_n - 0.32) * 0.72;
	if (cut < 0.04) {
		discard;
	}
	float fade = smoothstep(0.04, 0.65, cut);

	// Long unbroken obsidian flow threads running WITH the tube (reads by glassy shape in a dark cave)
	float w = 0.025 * sin(along * 0.16 + across * 4.2) + 0.012 * (_noise(vec2(along * 0.25, across * 3.0)) - 0.5);
	float t1 = abs(fract((across + w) * 6.0) - 0.5);
	float t2 = abs(fract((across - w * 0.7) * 18.0 + 0.31) - 0.5);
	float ridge = 1.0 - smoothstep(0.025, 0.11, t1);
	float fine_rib = 1.0 - smoothstep(0.035, 0.16, t2);
	float groove = 1.0 - smoothstep(0.38, 0.50, t1);

	// Sparse elongated volcanic glass bubbles (stretched ~5:1 along the run, symmetric in along!)
	float lane = floor((across + w) * 6.0);
	float lane_off = _hash2(vec2(lane, 17.3)) * 5.2;
	float spacing = 5.4;
	float cell_y = fract((along + lane_off) / spacing);
	float cy_sym = abs(cell_y - 0.5) * 2.0; // 0 at center, 1 at ends -> bidirectional!
	float cell_x = abs(fract((across + w) * 6.0) - 0.5) * 2.0;
	// Tall narrow spindle dimple (never a fat round "O"!)
	float spindle_d = length(vec2(cell_x * 2.45, cy_sym * 1.15));
	float bubble_pit = 1.0 - smoothstep(0.0, 0.55, spindle_d);
	float bubble_glint = (1.0 - smoothstep(0.42, 0.68, spindle_d)) * smoothstep(0.24, 0.44, spindle_d);
	// Catchlight stronger on side edges so bubbles read as concave glossy hollows, not white rings
	float side_glint = bubble_glint * smoothstep(0.2, 0.8, cell_x * 1.6);

	// Warm molten ember line along inner edge next to the hot middle (UV.x near 0.0)
	float ember_core = 1.0 - smoothstep(0.015, 0.17, across + (edge_n - 0.35) * 0.06);
	float ember_crust = 1.0 - smoothstep(0.08, 0.28, across + (edge_n - 0.35) * 0.08);
	float ember_flicker = 0.82 + 0.18 * _noise(vec2(along * 0.45, TIME * 0.7));
	float ember = ember_core * ember_flicker;

	// Subtle bidirectional glassy chevron ripples every 7 m (speed cue without road-paint look)
	float chev_u = abs(fract(along / 7.0 + 0.5) - 0.5);
	float chev_d = abs(chev_u - abs(across - 0.5) * 0.38);
	float chev_band = (1.0 - smoothstep(0.025, 0.085, chev_d)) * (1.0 - smoothstep(0.26, 0.46, abs(across - 0.5)));

	// Deep volcanic black glass with cool blue-slate specular ridges and warm molten inner lip
	vec3 obsidian = vec3(0.018, 0.022, 0.030);
	vec3 glass_ridge = vec3(0.11, 0.15, 0.20);
	vec3 glass_glint = vec3(0.26, 0.34, 0.44);
	vec3 ember_hot = vec3(1.00, 0.38, 0.07);
	vec3 ember_dim = vec3(0.46, 0.11, 0.02);

	vec3 col = obsidian;
	col = mix(col, glass_ridge, ridge * 0.72 + fine_rib * 0.28);
	col = mix(col, glass_glint, side_glint * 0.62 + chev_band * 0.48);
	col *= (1.0 - groove * 0.35 - bubble_pit * 0.58);
	col = mix(col, ember_dim, ember_crust * 0.52);
	col = mix(col, ember_hot, ember * 0.90);

	// Crisp specular glass surface vs rougher dimple pits
	ALBEDO = col;
	ROUGHNESS = clamp(0.11 + bubble_pit * 0.38 + groove * 0.18 - chev_band * 0.04, 0.07, 0.65);
	SPECULAR = 0.92;
	METALLIC = 0.38;
	ALPHA = fade;
	// Subtle cool glass sheen + bright inner ember line so it reads cleanly in the dark Sinkhole cave
	EMISSION = vec3(0.048, 0.074, 0.105) * (ridge * 0.58 + fine_rib * 0.18 + side_glint * 0.95 + chev_band * 1.10) * fade
		+ ember_hot * (ember * 1.35) * fade
		+ ember_dim * (ember_crust * 0.42) * fade;
}
