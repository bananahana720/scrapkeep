shader_type canvas_item;
render_mode unshaded;

// Unified lens post-processing pass: craft optics + stylized looks in one shader (zero swap hitch).
// Modes: 0 = standard, 1 = clean, 2 = dreamscape, 3 = field_tape, 4 = film_16mm.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

uniform int mode = 0;
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float grain_amount : hint_range(0.0, 0.25) = 0.018;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.22;
uniform vec3 vignette_tint = vec3(0.06, 0.09, 0.13);
uniform float aberration_amount : hint_range(0.0, 4.0) = 0.65;
uniform float halation_amount : hint_range(0.0, 1.0) = 0.18;
uniform float clock = 0.0;
uniform float motion_scale : hint_range(0.0, 1.0) = 1.0;
uniform float speed_impulse : hint_range(0.0, 1.0) = 0.0;
uniform float impact_impulse : hint_range(0.0, 1.0) = 0.0;
uniform float flash_guard : hint_range(0.0, 1.0) = 0.0;

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Per-pixel isotropic hash without floor(cell) + 1.0 seams (L42-safe).
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// Protect saturated warm/red combat hazard telegraphs from washout in stylized modes.
float threat_preserve(vec3 c) {
	float top = max(c.r, max(c.g, c.b));
	float bot = min(c.r, min(c.g, c.b));
	float sat = (top - bot) / max(top, 0.0001);
	float warm_danger = smoothstep(0.55, 0.85, c.r / max(top, 0.0001)) * (1.0 - smoothstep(0.45, 0.80, c.b / max(top, 0.0001)));
	return smoothstep(0.48, 0.78, sat) * smoothstep(0.22, 0.45, top) * warm_danger;
}

vec3 sample_outer_ca(vec2 uv, vec2 px, vec2 rad_dir, float ca_px, vec3 center_rgb) {
	if (ca_px <= 0.001) {
		return center_rgb;
	}
	vec2 shift = rad_dir * px * ca_px;
	float r = texture(screen_tex, clamp(uv + shift, vec2(0.0), vec2(1.0))).r;
	float b = texture(screen_tex, clamp(uv - shift, vec2(0.0), vec2(1.0))).b;
	return vec3(r, center_rgb.g, b);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = max(SCREEN_PIXEL_SIZE, vec2(0.00001));
	vec3 base_col = texture(screen_tex, uv).rgb;

	if (mode == 1 || strength <= 0.0001) {
		COLOR = vec4(base_col, 1.0);
	} else {
		vec2 delta = (uv - vec2(0.5)) * 2.0;
		float rad = length(delta);
		vec2 rad_dir = rad > 0.0001 ? delta / rad : vec2(0.0);

		// Strictly 0.0 inside inner 68% radius so aim reticle & combat threats remain razor sharp.
		float outer_ca = smoothstep(0.68, 1.35, rad);
		float live_speed = speed_impulse * motion_scale;
		float live_impact = impact_impulse * motion_scale * mix(1.0, 0.3, flash_guard);
		float flash_damp = mix(1.0, 0.35, flash_guard);

		// Cinema-cadence deterministic grain jitter (frozen when motion_scale == 0.0 or clock frozen).
		float grain_step = floor(clock * 24.0 * motion_scale);
		vec2 jitter = vec2(fract(grain_step * 0.6180339), fract(grain_step * 0.3819660)) * 512.0;
		vec2 frag_px = uv / px;

		vec3 col = base_col;

		if (mode == 0) {
			// Standard: Default Craft Optics.
			float ca_px = (aberration_amount + live_speed * 0.55 + live_impact * 0.85) * outer_ca;
			col = sample_outer_ca(uv, px, rad_dir, ca_px, base_col);

			// Strictly HDR-peak halation (lum > 1.25 only, so LDR danger marks <= 1.0 are untouched).
			if (halation_amount > 0.001) {
				vec2 h_off = px * 3.5;
				vec3 s0 = texture(screen_tex, clamp(uv + vec2( h_off.x,  h_off.y), vec2(0.0), vec2(1.0))).rgb;
				vec3 s1 = texture(screen_tex, clamp(uv + vec2(-h_off.x,  h_off.y), vec2(0.0), vec2(1.0))).rgb;
				vec3 s2 = texture(screen_tex, clamp(uv + vec2( h_off.x, -h_off.y), vec2(0.0), vec2(1.0))).rgb;
				vec3 s3 = texture(screen_tex, clamp(uv + vec2(-h_off.x, -h_off.y), vec2(0.0), vec2(1.0))).rgb;
				vec3 h_acc = s0 * max(luma(s0) - 1.25, 0.0)
					+ s1 * max(luma(s1) - 1.25, 0.0)
					+ s2 * max(luma(s2) - 1.25, 0.0)
					+ s3 * max(luma(s3) - 1.25, 0.0);
				col += (h_acc * 0.25) * vec3(1.08, 0.94, 0.84) * halation_amount * flash_damp * 0.22;
			}

			// Shadow/midtone luma-weighted fine film grain (vanishes cleanly in bright sky/highlights).
			float lum = luma(col);
			float g_weight = smoothstep(0.02, 0.16, lum) * (1.0 - smoothstep(0.50, 0.84, lum));
			float g = (hash12(frag_px + jitter) - 0.5) * 2.0;
			col += vec3(g * grain_amount * g_weight);

			// Subtle optical vignette tinted by world shadow hue + peripheral breathing.
			float vig_amt = clamp(vignette_strength + (live_speed * 0.07 + live_impact * 0.09) * outer_ca, 0.0, 0.62);
			float vig = smoothstep(0.58, 1.42, rad) * vig_amt;
			col = mix(col, col * (vec3(0.42) + vignette_tint * 1.45), vig);

		} else if (mode == 2) {
			// Dreamscape: painterly highlight diffusion veil, warm golden-lavender shadow lift,
			// gentle outer softness while keeping inner combat focus crisp & threat contrast high.
			float ca_px = (aberration_amount + live_speed * 0.50 + live_impact * 0.70) * outer_ca;
			col = sample_outer_ca(uv, px, rad_dir, ca_px, base_col);

			float keep = threat_preserve(base_col);
			float outer_soft = smoothstep(0.54, 1.28, rad);

			// Radial highlight diffusion + gentle outer painterly softness.
			vec2 d_off = px * 4.5;
			vec3 t0 = texture(screen_tex, clamp(uv + vec2( d_off.x,  d_off.y), vec2(0.0), vec2(1.0))).rgb;
			vec3 t1 = texture(screen_tex, clamp(uv + vec2(-d_off.x,  d_off.y), vec2(0.0), vec2(1.0))).rgb;
			vec3 t2 = texture(screen_tex, clamp(uv + vec2( d_off.x, -d_off.y), vec2(0.0), vec2(1.0))).rgb;
			vec3 t3 = texture(screen_tex, clamp(uv + vec2(-d_off.x, -d_off.y), vec2(0.0), vec2(1.0))).rgb;
			vec3 soft_avg = (t0 + t1 + t2 + t3) * 0.25;
			col = mix(col, soft_avg, outer_soft * 0.32 * (1.0 - keep * 0.8));

			vec3 bloom_acc = t0 * smoothstep(0.74, 1.18, luma(t0))
				+ t1 * smoothstep(0.74, 1.18, luma(t1))
				+ t2 * smoothstep(0.74, 1.18, luma(t2))
				+ t3 * smoothstep(0.74, 1.18, luma(t3));
			vec3 veil = (bloom_acc * 0.25) * vec3(1.08, 0.98, 0.90) * halation_amount * flash_damp * 0.34;
			col += veil * (1.0 - keep * 0.65);

			// Warm golden-lavender shadow lift preserving mid/high threat contrast.
			float lum = luma(col);
			float shadow_w = pow(1.0 - smoothstep(0.0, 0.44, lum), 1.65);
			vec3 shadow_lift = mix(vec3(0.11, 0.085, 0.145), vec3(0.145, 0.11, 0.075), clamp(uv.y, 0.0, 1.0));
			col = mix(col, max(col, shadow_lift), shadow_w * 0.42 * (1.0 - keep * 0.7));

			float g_weight = smoothstep(0.02, 0.18, lum) * (1.0 - smoothstep(0.55, 0.88, lum));
			float g = (hash12(frag_px + jitter) - 0.5) * 2.0;
			col += vec3(g * grain_amount * g_weight);

			float vig_amt = clamp(vignette_strength + (live_speed * 0.07 + live_impact * 0.08) * outer_ca, 0.0, 0.65);
			float vig = smoothstep(0.56, 1.40, rad) * vig_amt;
			vec3 dream_tint = mix(vignette_tint, vec3(0.12, 0.09, 0.16), 0.45);
			col = mix(col, col * (vec3(0.45) + dream_tint * 1.4), vig);

		} else if (mode == 3) {
			// Field tape: industrial camcorder inspection tape with fine scanlines,
			// horizontal luma/chroma separation bleed, CRT/lens corner gate vignette,
			// and gentle tracking breath (completely halted under reduced_motion).
			float breath_y = motion_scale * sin(clock * 1.35) * px.y * 0.85;
			float band_phase = fract(uv.y * 1.4 - clock * 0.09 * motion_scale);
			float band_env = smoothstep(0.0, 0.02, band_phase) * (1.0 - smoothstep(0.02, 0.07, band_phase));
			float track_x = motion_scale * band_env * sin(clock * 11.0 + uv.y * 40.0) * px.x * 1.2;
			vec2 tape_uv = clamp(uv + vec2(track_x, breath_y), vec2(0.0), vec2(1.0));

			vec3 sharp_rgb = texture(screen_tex, tape_uv).rgb;
			float y_luma = luma(sharp_rgb);

			// Horizontal chroma separation keeps luma razor sharp while bleeding colour slightly.
			float bleed_px = (aberration_amount * 1.6 + live_speed * 0.7 + live_impact * 1.1) * mix(0.45, 1.25, outer_ca);
			vec2 c_off = vec2(px.x * bleed_px, 0.0);
			vec3 c_plus = texture(screen_tex, clamp(tape_uv + c_off, vec2(0.0), vec2(1.0))).rgb;
			vec3 c_minus = texture(screen_tex, clamp(tape_uv - c_off, vec2(0.0), vec2(1.0))).rgb;
			vec3 chroma_avg = vec3(c_plus.r, sharp_rgb.g, c_minus.b);
			vec3 chroma_delta = chroma_avg - vec3(luma(chroma_avg));
			col = vec3(y_luma) + chroma_delta * 1.04;

			// Delicate fine scanline texture (gentle enough to preserve fine detail).
			float scan_wave = 0.5 + 0.5 * sin((frag_px.y + motion_scale * clock * 4.5) * 3.14159265);
			col *= 1.0 - scan_wave * 0.065;

			// Shadow/midtone tape grain (frozen under reduced_motion).
			float g_weight = smoothstep(0.01, 0.14, y_luma) * (1.0 - smoothstep(0.62, 0.92, y_luma));
			float g = (hash12(frag_px + jitter) - 0.5) * 2.0;
			col += vec3(g * grain_amount * g_weight);

			// Industrial optical/CRT rounded corner gate vignette.
			vec2 q = abs(delta);
			float gate = pow(pow(q.x, 4.0) + pow(q.y, 4.0), 0.25);
			float vig_amt = clamp(vignette_strength + (live_speed * 0.07 + live_impact * 0.10) * outer_ca, 0.0, 0.72);
			float vig = smoothstep(0.74, 1.26, gate) * vig_amt;
			vec3 gate_tint = mix(vignette_tint, vec3(0.05, 0.08, 0.07), 0.40);
			col = mix(col, col * (vec3(0.32) + gate_tint * 1.3), vig);

		} else {
			// Mode 4 (film_16mm): warm 16mm photographic halation, organic dual-scale grain,
			// subtle warm shadow toe & optical gate vignette.
			float ca_px = (aberration_amount + live_speed * 0.55 + live_impact * 0.85) * outer_ca;
			col = sample_outer_ca(uv, px, rad_dir, ca_px, base_col);

			// Warm 16mm remjet-free photographic halation around bright highlights.
			if (halation_amount > 0.001) {
				vec2 h1 = px * 4.5;
				vec2 h2 = px * 9.0;
				vec3 a0 = texture(screen_tex, clamp(uv + vec2( h1.x,  h1.y), vec2(0.0), vec2(1.0))).rgb;
				vec3 a1 = texture(screen_tex, clamp(uv + vec2(-h1.x,  h1.y), vec2(0.0), vec2(1.0))).rgb;
				vec3 a2 = texture(screen_tex, clamp(uv + vec2( h1.x, -h1.y), vec2(0.0), vec2(1.0))).rgb;
				vec3 a3 = texture(screen_tex, clamp(uv + vec2(-h1.x, -h1.y), vec2(0.0), vec2(1.0))).rgb;
				vec3 b0 = texture(screen_tex, clamp(uv + vec2( h2.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
				vec3 b1 = texture(screen_tex, clamp(uv + vec2(-h2.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
				vec3 b2 = texture(screen_tex, clamp(uv + vec2(0.0,  h2.y), vec2(0.0), vec2(1.0))).rgb;
				vec3 b3 = texture(screen_tex, clamp(uv + vec2(0.0, -h2.y), vec2(0.0), vec2(1.0))).rgb;
				vec3 halo = (
					a0 * smoothstep(0.84, 1.32, luma(a0))
					+ a1 * smoothstep(0.84, 1.32, luma(a1))
					+ a2 * smoothstep(0.84, 1.32, luma(a2))
					+ a3 * smoothstep(0.84, 1.32, luma(a3))
					+ (b0 * smoothstep(0.86, 1.35, luma(b0))
					+ b1 * smoothstep(0.86, 1.35, luma(b1))
					+ b2 * smoothstep(0.86, 1.35, luma(b2))
					+ b3 * smoothstep(0.86, 1.35, luma(b3))) * 0.65
				) / 6.6;
				col += halo * vec3(1.18, 0.52, 0.24) * halation_amount * flash_damp * 0.36;
			}

			// Subtle warm 16mm shadow toe.
			float lum = luma(col);
			float toe = pow(1.0 - smoothstep(0.0, 0.36, lum), 1.85);
			col += vec3(0.024, 0.017, 0.010) * toe;

			// Organic dual-scale 16mm film grain (fine + 2px emulsion clump, L42-safe).
			float g_weight = smoothstep(0.02, 0.14, lum) * (1.0 - smoothstep(0.60, 0.92, lum));
			float g_fine = (hash12(frag_px + jitter) - 0.5) * 2.0;
			vec2 coarse_px = floor(frag_px * 0.5);
			float g_clump = (hash12(coarse_px * 1.37 + jitter * 0.73) - 0.5) * 2.0;
			float g_mix = g_fine * 0.45 + g_clump * 0.55;
			col += vec3(g_mix * 1.04, g_mix * 1.00, g_mix * 0.92) * grain_amount * g_weight;

			// Optical 16mm gate vignette tinted warmly with world shadow hue.
			vec2 q = abs(delta);
			float gate = pow(pow(q.x, 3.4) + pow(q.y, 3.4), 1.0 / 3.4);
			float vig_amt = clamp(vignette_strength + (live_speed * 0.07 + live_impact * 0.09) * outer_ca, 0.0, 0.68);
			float vig = smoothstep(0.66, 1.32, gate) * vig_amt;
			vec3 film_tint = mix(vignette_tint, vec3(0.11, 0.075, 0.055), 0.48);
			col = mix(col, col * (vec3(0.36) + film_tint * 1.4), vig);
		}

		vec3 final_rgb = mix(base_col, clamp(col, vec3(0.0), vec3(4.0)), strength);
		COLOR = vec4(final_rgb, 1.0);
	}
}
