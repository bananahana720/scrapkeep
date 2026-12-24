// What a piece of scrap once was: teal enamel on its broad faces, chipped through to worn steel. Bolts, teeth and
// broken edges carry the pale paint and stay bare, the dark joints stay dark. No alpha, no enamel.
uniform vec4 enamel : source_color = vec4(0.0);
// How much of a broad face has lost its enamel.
uniform float chipped = 0.46;
// The mint glow and the dark outline would hide paint and steel, so a painted piece keeps this little of them. It is
// lifted out of the shade by its own colours instead.
uniform float painted_glow = 0.05;
uniform float painted_ink = 0.25;
uniform float painted_lift = 0.5;

float scrap_grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	vec4 corner = vec4(cell, cell + 1.0);
	vec4 h = fract(sin(corner.xzxz * 127.1 + corner.yyww * 311.7) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// Enamel breaks off in flakes with straight edges. How much of this place is still coated, and in y how near the
// broken edge is on the bare side.
vec2 scrap_flakes(vec2 uv) {
	vec2 p = uv * 13.0;
	vec2 cell = floor(p);
	float first = 9.0;
	float second = 9.0;
	float held = 0.0;
	float beside = 0.0;
	for (int i = 0; i < 9; i++) {
		vec2 at = cell + vec2(float(i % 3) - 1.0, float(i / 3) - 1.0);
		vec2 h = fract(sin(vec2(dot(at, vec2(127.1, 311.7)), dot(at, vec2(269.5, 183.3)))) * 43758.5453);
		vec2 seed = at + 0.1 + 0.8 * h;
		float far = length(p - seed);
		// Neighbours go together: large bare patches, with a few single flakes gone.
		float hold = step(chipped, 0.75 * scrap_grain(seed * 0.22 + 7.3) + 0.25 * h.x);
		if (far < first) {
			second = first;
			beside = held;
			first = far;
			held = hold;
		} else if (far < second) {
			second = far;
			beside = hold;
		}
	}
	float pixel = max(fwidth(p.x), fwidth(p.y));
	float gap = second - first;
	float sharp = mix(0.5 * (held + beside), held, clamp(gap / max(pixel, 0.02), 0.0, 1.0));
	float edge = (1.0 - held) * beside * (1.0 - smoothstep(0.06, 0.2, gap)) * (1.0 - smoothstep(0.15, 0.5, pixel));
	return vec2(sharp, edge);
}

// The colour in rgb, and in a how much of it is enamel.
vec4 scrap_paint(vec3 paint, vec2 uv) {
	float tone = dot(paint, vec3(0.3, 0.6, 0.1));
	float broad = smoothstep(0.035, 0.055, tone) * (1.0 - smoothstep(0.29, 0.36, tone));
	vec2 flakes = scrap_flakes(uv);
	float coat = broad * flakes.x;
	// Fine scratches in the bare steel, gone before they are finer than a pixel, and darker patches where hands and
	// weather were.
	float near = 1.0 - smoothstep(0.2, 0.6, fwidth(uv.y) * 95.0);
	float scratch = mix(0.5, scrap_grain(uv * vec2(6.0, 95.0)), near);
	float worn = scrap_grain(uv * 5.0 + 1.7);
	vec3 steel = mix(max(paint * 0.62, vec3(0.03)), vec3(0.25, 0.255, 0.26), broad * 0.85) * mix(0.8, 1.2, scratch) * mix(0.7, 1.1, worn);
	steel = mix(steel, vec3(0.075, 0.036, 0.022), 0.8 * broad * flakes.y);
	vec3 glaze = enamel.rgb * mix(0.85, 1.08, scrap_grain(uv * 2.0 + 3.1)) * mix(0.75, 1.1, smoothstep(0.05, 0.27, tone));
	return vec4(mix(steel, glaze, coat), coat);
}
