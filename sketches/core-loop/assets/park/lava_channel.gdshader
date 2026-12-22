shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Sinkhole lava_channel floor & banks: dark volcanic basalt with organic,
// branching, varying-width cooling lava veins centered along the trough
// toward the mouth (zero painted cream edge lines, zero zigzag strips).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_metres = 9.0;

varying vec3 v_world;
varying float v_local_x;
varying float v_local_z;

float h12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(h12(i), h12(floor(i + vec2(1.5, 0.5))), f.x),
		mix(h12(floor(i + vec2(0.5, 1.5))), h12(floor(i + 1.5)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * vn(p);
		p = rot * p * 2.04 + vec2(11.3, 4.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_local_x = VERTEX.x;
	v_local_z = VERTEX.z;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = v_world.xz / tile_metres;
	vec3 rock_src = texture(albedo_tex, uv).rgb;
	vec3 n_src = texture(normal_tex, uv).rgb;
	float r_src = texture(rough_tex, uv).r;

	// Match surrounding dark cracked basalt terrain so the channel edges dissolve cleanly
	float grain = dot(rock_src, vec3(0.3, 0.59, 0.11));
	float macro = fbm(v_world.xz * 0.09);
	float crack_net = abs(fbm(v_world.xz * 0.34) - 0.5);
	float cold_crack = 1.0 - smoothstep(0.015, 0.055, crack_net);
	vec3 basalt_dark = vec3(0.036, 0.036, 0.044);
	vec3 basalt_mid = vec3(0.095, 0.090, 0.092);
	vec3 base_col = mix(basalt_dark, basalt_mid, clamp(grain * 0.90 + macro * 0.30 - 0.14, 0.0, 1.0));
	base_col *= (1.0 - cold_crack * 0.58);

	// Wet glassy shoulder sheen along curved walls (catches warm crew lamps & rim light)
	float bank_mask = smoothstep(4.5, 11.8, abs(v_local_x));
	vec3 scoria_tint = vec3(0.055, 0.048, 0.050);
	base_col = mix(base_col, scoria_tint, bank_mask * 0.52);

	// Domain-warped organic primary cooling lava vein following the channel centreline
	vec2 wp = v_world.xz;
	float warp_a = (fbm(wp * 0.065 + vec2(1.7, 9.2)) - 0.5) * 6.0;
	float warp_b = (fbm(wp * 0.19 + vec2(5.4, 2.1)) - 0.5) * 2.0;
	float vein_dist = abs(v_local_x + warp_a + warp_b);

	// Swell and pinch width naturally along the flow (0.38 m to 1.95 m half-width)
	float swell = fbm(vec2(v_local_z * 0.055, v_world.x * 0.04) + vec2(3.1, 7.9));
	float pinch = smoothstep(0.18, 0.85, swell);
	float half_w = mix(0.38, 1.95, pinch);

	// Keep molten lava cleanly inside the trough floor away from outer edges and ends
	float floor_fade = 1.0 - smoothstep(4.2, 8.8, abs(v_local_x));
	float end_fade = smoothstep(0.0, 3.5, v_local_z) * smoothstep(58.0, 52.0, v_local_z);
	// Secondary branching fissures forking organically outward across the trough floor
	float branch_field = fbm(wp * 0.16 + vec2(warp_b * 0.45, -warp_a * 0.18));
	float ridge = abs(branch_field - 0.5);
	float branch_env = (1.0 - smoothstep(1.1, 7.2, vein_dist)) * floor_fade * end_fade;
	float branch_w = mix(0.028, 0.085, fbm(wp * 0.31 + vec2(4.2, 1.3)));
	float branch_glow = (1.0 - smoothstep(branch_w * 0.25, branch_w, ridge)) * branch_env;
	float branch_crust = (1.0 - smoothstep(branch_w, branch_w * 2.4, ridge)) * branch_env;

	// Primary vein glow & dark cooled slag crust bevel
	float aa = max(fwidth(vein_dist), 0.04);
	float vein_edge = (1.0 - smoothstep(half_w * 0.35, half_w + aa, vein_dist)) * floor_fade * end_fade;
	float vein_core = (1.0 - smoothstep(half_w * 0.08, half_w * 0.52 + aa, vein_dist)) * floor_fade * end_fade;
	float crust_band = (1.0 - smoothstep(half_w * 0.75, half_w * 1.95 + 0.5, vein_dist)) * (1.0 - vein_edge) * floor_fade;

	// Break up cooling surface crust so widest pools glow deepest molten amber-gold
	float crust_skin = fbm(wp * 0.52 + vec2(TIME * 0.025, 0.0));
	float heat_mod = mix(0.62, 1.0, pinch) * smoothstep(0.18, 0.78, 1.0 - crust_skin * 0.55 + vein_core * 0.45);
	float molten_mask = clamp(max(vein_edge * heat_mod, branch_glow * 0.78), 0.0, 1.0);
	float core_mask = clamp(vein_core * heat_mod * (0.45 + 0.55 * pinch) + branch_glow * 0.32, 0.0, 1.0);

	// Dark cooled basalt crust framing the glowing vein and forks
	float all_crust = clamp(max(crust_band, branch_crust * 0.85), 0.0, 1.0);
	base_col = mix(base_col, vec3(0.018, 0.017, 0.022), all_crust * 0.88);

	// Warm ember -> deep orange -> bright amber-gold in widest cores
	vec3 ember_dim = vec3(0.26, 0.055, 0.010);
	vec3 ember_hot = vec3(0.95, 0.34, 0.045);
	vec3 ember_core = vec3(1.00, 0.76, 0.24);
	vec3 lava_col = mix(ember_dim, ember_hot, smoothstep(0.12, 0.62, molten_mask));
	lava_col = mix(lava_col, ember_core, smoothstep(0.42, 0.92, core_mask));

	ALBEDO = mix(base_col, lava_col * 0.45, molten_mask * 0.82);
	NORMAL_MAP = n_src;
	NORMAL_MAP_DEPTH = mix(1.08, 0.35, molten_mask);
	float wet_rough = mix(0.76, 0.32, bank_mask * smoothstep(0.32, 0.76, macro + grain * 0.3));
	ROUGHNESS = clamp(mix(wet_rough, 0.40, all_crust * 0.4) + (r_src - 0.5) * 0.16, 0.26, 0.90);
	METALLIC = mix(0.04, 0.14, bank_mask * (1.0 - molten_mask));
	EMISSION = lava_col * (molten_mask * mix(0.62, 1.0, core_mask));
}
