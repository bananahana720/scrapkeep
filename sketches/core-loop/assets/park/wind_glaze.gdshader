shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// World 3 Highdraft (`wind`) speed strip: doped sailcloth canvas runner pegged with rope.
// UV.x = 0 (inner edge) .. 1 (outer edge)
// UV.y = distance along strip in metres (symmetric patterns only — boost works both ways!)
// UV2.x = distance in metres to nearest strip edge (for soft ground fade)
// UV2.y = half-length of strip in metres

float _hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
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

void vertex() {
	// Gentle slow wind ripple running along the canvas runner (pinned flat at edges!)
	float edge_pin = smoothstep(0.0, 0.45, UV2.x);
	float ripple = sin(UV.y * 0.85 + TIME * 2.4) * 0.045 * edge_pin;
	VERTEX.y += ripple;
}

void fragment() {
	float across = clamp(UV.x, 0.0, 1.0);
	float along = UV.y;
	float edge_m = UV2.x;

	float fade = smoothstep(0.02, 0.28, edge_m);
	if (fade < 0.02) {
		discard;
	}

	// Fine woven sailcloth warp & weft texture
	float warp = 0.5 + 0.5 * sin(across * 160.0);
	float weft = 0.5 + 0.5 * sin(along * 46.0);
	float weave = (warp * 0.5 + weft * 0.5) * 0.06;
	float cloth_var = _noise(vec2(across * 4.0, along * 0.35));

	// Lengthwise stitched seams dividing the runner into 3 sail panels
	float seam_d = min(abs(across - 0.333), abs(across - 0.667));
	float seam = 1.0 - smoothstep(0.008, 0.022, seam_d);
	float stitch = step(0.45, fract(along * 3.0)) * seam;

	// Rope edging running down BOTH edges (UV.x near 0.04 and 0.96) with braided twist
	float rope_d = min(abs(across - 0.045), abs(across - 0.955));
	float rope = 1.0 - smoothstep(0.018, 0.042, rope_d);
	float twist = 0.5 + 0.5 * sin(along * 18.0 + across * 32.0);

	// Pegged grommet tie-downs every 4.0 m along BOTH edges (symmetric!)
	float peg_y = abs(fract(along / 4.0 + 0.5) - 0.5) * 4.0;
	float peg_x = min(abs(across - 0.065), abs(across - 0.935));
	float peg = 1.0 - smoothstep(0.18, 0.32, length(vec2(peg_x * 6.5, peg_y)));

	// Subtle slow wind sheen wave passing along the cloth
	float wave = 0.5 + 0.5 * sin(along * 0.85 + TIME * 2.4);

	// Symmetric bidirectional sail-stripe chevron (mirrored along both sides of centerline!)
	float chev_u = abs(fract(along / 5.5 + 0.5) - 0.5);
	float chev = (1.0 - smoothstep(0.05, 0.14, abs(chev_u - abs(across - 0.5) * 0.42))) * (1.0 - smoothstep(0.24, 0.38, abs(across - 0.5)));

	// Weathered unbleached doped sailcloth tuned for full golden sun (never blows out to white!)
	vec3 canvas = vec3(0.46, 0.41, 0.33) * (0.90 + 0.16 * cloth_var + weave);
	canvas *= (0.92 + 0.12 * wave);
	vec3 stripe_col = vec3(0.17, 0.12, 0.07);
	vec3 seam_col = vec3(0.24, 0.20, 0.15);
	vec3 rope_col = vec3(0.36, 0.27, 0.16) * (0.76 + 0.38 * twist);
	vec3 peg_col = vec3(0.11, 0.10, 0.10);

	vec3 col = mix(canvas, stripe_col, chev * 0.90);
	col = mix(col, seam_col, seam * 0.72);
	col = mix(col, vec3(0.62, 0.56, 0.46), stitch * 0.45);
	col = mix(col, rope_col, rope);
	col = mix(col, peg_col, peg);

	ALBEDO = col;
	ROUGHNESS = clamp(mix(0.78, 0.94, rope) - wave * 0.08, 0.62, 0.98);
	SPECULAR = 0.22;
	ALPHA = fade;
}
