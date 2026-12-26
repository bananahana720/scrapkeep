// What a piece of scrap once was: teal enamel over the worn steel. Paint breaks where a thing gets hit, so it is gone in
// ragged stretches along the edges, corners and rims, and in a few larger flakes on a face. Bolts, teeth and dark joints
// are bare steel. No alpha, no enamel.
uniform vec4 enamel : source_color = vec4(0.0);
// How deep the paint is gone where an edge was hit hard, in metres, how much of the edges was spared (0 to 1), and how
// many of the faces' flakes are gone.
uniform float broken_m = 0.075;
uniform float spared = 0.55;
uniform float flakes_gone = 0.14;
// A painted piece is lifted out of the shade by its own colours, and the enamel of a laid one shines.
uniform float painted_lift = 0.5;
uniform float painted_shine = 1.1;
// A fallen piece stands on a dark foot and has dark flanks where they turn away, so that its outline holds on pale sand.
// How high up the piece the foot goes, how dark it is, and how dark the flanks.
uniform float foot_high = 0.42;
uniform float foot_dark = 0.8;
uniform float flank_ink = 0.6;
// Metres to the sharp edges round this place, and how high up the piece it is (scrap_edges.gd).
varying vec4 edges;
varying float height;

float scrap_grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	vec4 corner = vec4(cell, cell + 1.0);
	vec4 h = fract(sin(corner.xzxz * 127.1 + corner.yyww * 311.7) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

// Cracked like glass: a number for this splinter and for the one beside it, and how far the crack between them is.
vec3 scrap_splinter(vec2 p) {
	vec2 cell = floor(p);
	vec2 near = vec2(9.0);
	vec2 pick = vec2(0.0);
	for (int i = 0; i < 9; i++) {
		vec2 at = cell + vec2(float(i % 3) - 1.0, float(i / 3) - 1.0);
		vec2 h = fract(sin(vec2(dot(at, vec2(127.1, 311.7)), dot(at, vec2(269.5, 183.3)))) * 43758.5453);
		float far = length(p - at - 0.1 - 0.8 * h);
		if (far < near.x) {
			near = vec2(far, near.x);
			pick = vec2(h.x, pick.x);
		} else if (far < near.y) {
			near.y = far;
			pick.y = h.x;
		}
	}
	return vec3(pick, near.y - near.x);
}

// How much enamel is left here in x, and in y how much rust sits where it broke off.
vec2 scrap_enamel(vec3 paint, vec2 uv) {
	float tone = dot(paint, vec3(0.3, 0.6, 0.1));
	float broad = smoothstep(0.035, 0.055, tone) * (1.0 - smoothstep(0.29, 0.36, tone));
	// Two edges that meet wear a corner off sooner than one alone.
	float edge = pow(dot(pow(edges + 0.004, vec4(-3.0)), vec4(1.0)), -1.0 / 3.0);
	// Some stretches are hit hard, others hardly at all.
	float hit = smoothstep(spared, spared + 0.22, scrap_grain(uv * 3.4 + 7.3));
	float reach = broken_m * hit + 0.004;
	float ragged = broken_m * 0.6 * hit + 0.006;
	float pixel = max(fwidth(uv.x), fwidth(uv.y)) * 0.7;
	float soft = max(pixel, 0.0015);
	if (broad <= 0.0) { return vec2(0.0); }
	// The two crackings cost most of the paint, so each is worked out only where it can show.
	vec3 flake = scrap_splinter(uv * 4.2 + 3.7);
	bool torn = flake.x <= flakes_gone;
	bool worn_edge = edge - reach < ragged * 0.5 + max(soft, 0.016);
	if (!torn && !worn_edge) { return vec2(broad, 0.0); }
	vec3 chip = scrap_splinter(uv * 15.0);
	vec2 left = smoothstep(vec2(-soft), vec2(soft), vec2(edge - reach) + (chip.xy - 0.5) * ragged);
	float coat = mix(0.5 * (left.x + left.y), left.x, clamp(chip.z / max(pixel * 22.0, 0.03), 0.0, 1.0));
	// A few larger flakes in the middle of a face.
	float hole = torn ? smoothstep(-soft * 6.0, soft * 6.0, flake.z - 0.16 - 0.16 * chip.x) : 0.0;
	coat *= 1.0 - hole;
	float rust = (1.0 - smoothstep(0.0, 0.016, abs(edge - reach + (chip.x - 0.5) * ragged))) * (1.0 - smoothstep(0.004, 0.012, pixel));
	return vec2(broad * coat, broad * (1.0 - coat) * rust);
}

// Fine scratches in bare steel, gone before they are finer than a pixel, and darker patches.
float scrap_scratches(vec2 uv) {
	float near = 1.0 - smoothstep(0.2, 0.6, fwidth(uv.y) * 95.0);
	return mix(0.8, 1.2, mix(0.5, scrap_grain(uv * vec2(6.0, 95.0)), near)) * mix(0.75, 1.1, scrap_grain(uv * 5.0 + 1.7));
}

// The steel under the enamel: the same worn metal on every part, a little darker in the joints and paler on the bolts.
vec3 scrap_steel(float pale, vec2 uv) {
	return vec3(0.25, 0.255, 0.26) * mix(0.7, 1.3, pale) * scrap_scratches(uv);
}
