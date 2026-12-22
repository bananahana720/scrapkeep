shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// World 2 Sinkhole (`bore`) speed strip: quenched black obsidian glass beside the hot lava lip.
// Pure black volcanic glass, one long soft highlight, a few subtle conchoidal fracture chips, zero blue streaks.
// Keeps the warm glowing lip along the lava side (UV.x near 0) so the player still sees where it burns.
// UV.x = 0 (inner edge next to hot middle) .. 1 (outer rock edge)
// UV.y = continuous arc-length distance along the tube chain in metres
// UV2.x = distance in metres to nearest outer edge or chain end (for soft rock fade)
// UV2.y = half-length of chain in metres

float _hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float _noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(_hash2(i), _hash2(floor(i + vec2(1.5, 0.5))), f.x),
		mix(_hash2(floor(i + vec2(0.5, 1.5))), _hash2(floor(i + 1.5)), f.x),
		f.y
	);
}

float _fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * _noise(p);
		p = p * 2.03 + vec2(5.2, 1.7);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	float across = clamp(UV.x, 0.0, 1.0);
	float along = UV.y;
	float edge_m = UV2.x;

	// Organic edge feathering into surrounding basalt without hard cutout spikes.
	float edge_n = _fbm(vec2(along * 0.24, across * 2.2));
	float cut = edge_m - (edge_n - 0.50) * 0.42;
	if (cut < 0.04) {
		discard;
	}
	float fade = smoothstep(0.04, 0.65, cut);

	// Distance-aware fade so fine fracture detail disappears cleanly before shimmering.
	float px_m = max(length(vec2(dFdx(along), dFdy(along))), 0.001);
	float chip_fade = 1.0 - smoothstep(0.06, 0.35, px_m);

	// Sparse conchoidal obsidian chips: broad shallow curved shell-like ripples scattered unevenly.
	vec2 chip_cell = floor(vec2(along * 0.19, across * 1.45));
	vec2 chip_f = fract(vec2(along * 0.19, across * 1.45));
	float chip_seed = _hash2(chip_cell + vec2(13.7, 7.1));
	float has_chip = step(0.68, chip_seed);
	vec2 chip_c = vec2(0.25 + 0.5 * _hash2(chip_cell + vec2(3.1, 9.4)), 0.30 + 0.4 * _hash2(chip_cell + vec2(8.2, 2.5)));
	vec2 cd = (chip_f - chip_c) * vec2(1.0, 0.72);
	float cr = length(cd);
	float shell = has_chip * (1.0 - smoothstep(0.18, 0.36, cr)) * smoothstep(0.05, 0.18, cr) * chip_fade;
	float shell_rings = (0.5 + 0.5 * sin(cr * 36.0)) * shell;
	float shell_rim = has_chip * (1.0 - smoothstep(0.0, 0.045, abs(cr - 0.28))) * chip_fade;

	// Very subtle broad surface undulation for one long, soft highlight along the obsidian ribbon.
	float swell = _noise(vec2(along * 0.08, across * 1.2)) - 0.5;
	float dome = 1.0 - pow(abs(across - 0.48) * 2.0, 2.0);
	float soft_highlight = clamp(dome, 0.0, 1.0) * (0.68 + 0.32 * _noise(vec2(along * 0.05, 3.1)));

	// Subtle neutral tangent perturbation for chips only (zero striped ribbons).
	vec2 chip_dir = cr > 0.001 ? cd / cr : vec2(0.0, 1.0);
	vec3 glass_n = normalize(NORMAL + vec3(chip_dir.y * (shell_rings * 0.12 - shell_rim * 0.18), 0.0, chip_dir.x * (shell_rings * 0.12 - shell_rim * 0.18) + swell * 0.04));
	NORMAL = glass_n;

	// Crisp molten ember lip along the inner edge next to the lava (kept to mark where it burns).
	float lip_warp = (edge_n - 0.5) * 0.028;
	float ember_core = 1.0 - smoothstep(0.008, 0.056, across + lip_warp);
	float ember_crust = 1.0 - smoothstep(0.028, 0.115, across + lip_warp * 1.1);
	float ember_flicker = 0.88 + 0.12 * _noise(vec2(along * 0.38 - TIME * 1.1, TIME * 0.45));
	float ember = ember_core * ember_flicker;

	// Pure black obsidian albedo with neutral charcoal chip rim & faint grazing sheen (zero blue streaks).
	float ndv = clamp(dot(glass_n, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.8);
	vec3 obsidian = vec3(0.016, 0.016, 0.018) + vec3(0.068, 0.064, 0.060) * (fresnel * (0.40 + 0.60 * soft_highlight));
	vec3 chip_tint = vec3(0.056, 0.054, 0.052);
	vec3 ember_hot = vec3(1.00, 0.38, 0.07);
	vec3 ember_dim = vec3(0.36, 0.075, 0.012);

	vec3 col = mix(obsidian, chip_tint, shell_rim * 0.80 + shell_rings * 0.25);
	col = mix(col, ember_dim, ember_crust * 0.38);
	col = mix(col, ember_hot, ember * 0.94);

	ALBEDO = col;
	// Smooth glassy obsidian gives one long soft specular reflection; chipped edges catch roughness contrast.
	ROUGHNESS = clamp(0.09 + 0.08 * (1.0 - soft_highlight) + shell_rim * 0.30 + shell_rings * 0.09 + ember_crust * 0.16, 0.06, 0.58);
	SPECULAR = 0.90;
	METALLIC = 0.0;
	ALPHA = fade;
	// Zero blue emission; keep only the crisp warm burn lip on the lava side and a subtle neutral grazing reflection.
	EMISSION = ember_hot * (ember * 1.25) * fade + ember_dim * (ember_crust * 0.22) * fade
		+ vec3(0.018, 0.017, 0.016) * (soft_highlight * fresnel) * fade;
}
