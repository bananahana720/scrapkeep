shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

varying flat vec4 piece;

void vertex() {
	piece = INSTANCE_CUSTOM;
	if (piece.x == 2.0) {
		// The midpoint is sampled from the same accelerating arc as the metal.
		VERTEX.x *= 1.0 - UV.y;
		VERTEX.x += 4.0 * UV.y * (1.0 - UV.y) * piece.z;
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float token = piece.x;
	float cog = token < 1.5 ? token : piece.y;
	vec3 ink = vec3(0.021, 0.025, 0.037);
	vec3 bronze = vec3(0.43, 0.073, 0.003);
	vec3 shade = mix(vec3(0.008, 0.29, 0.18), bronze, cog);
	vec3 enamel = mix(vec3(0.02, 1.06, 0.53), vec3(1.80, 0.63, 0.01), cog);
	vec3 shine = mix(vec3(1.58, 2.65, 2.15), vec3(3.45, 2.34, 0.61), cog);
	vec3 col;
	float alpha = piece.w;
	if (token < 1.5) {
		float level = max(UV2.x, 0.0);
		col = mix(ink, shade, smoothstep(0.10, 0.28, level));
		col = mix(col, enamel, smoothstep(0.28, 0.66, level));
		col = mix(col, shine, smoothstep(0.78, 1.0, level));
		float sweep = abs(dot(p, vec2(0.80, -0.43)) - piece.y);
		float gleam = 1.0 - smoothstep(0.04, 0.22, sweep);
		col += shine * (0.55 * gleam * level * piece.z);
		if (cog < 0.5 && UV2.y > 0.13) {
			float cuts = abs(abs(p.y - p.x * 0.28) - 0.14);
			float notch = (1.0 - smoothstep(0.055, 0.085, cuts)) * (1.0 - smoothstep(0.40, 0.45, abs(p.x)));
			col = mix(col, ink, notch);
			col = mix(col, shine, 1.0 - smoothstep(0.055, 0.095, length(abs(p) - vec2(0.58, 0.28))));
		}
	} else if (token < 2.5) {
		float head = 1.0 - UV.y;
		float d = abs(p.x);
		col = mix(enamel, shine, 1.0 - smoothstep(0.0, 0.40, d));
		alpha *= head * (1.0 - smoothstep(0.5, 1.0, d));
	} else {
		vec2 q = abs(p);
		float star = 1.0 - smoothstep(0.0, 0.95, sqrt(q.x) + sqrt(q.y));
		float glow = 1.0 - smoothstep(0.09, 0.60, length(q));
		col = mix(enamel, shine * 1.7, min(1.0, star * 4.0));
		alpha *= min(1.0, star * 3.7 + glow * 0.48) * (1.0 - piece.z);
	}
	ALBEDO = col;
	ALPHA = alpha;
}
