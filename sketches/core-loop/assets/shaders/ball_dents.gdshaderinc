// The dents a ball has taken in this run (ball_dents.gd): bare metal with a chipped edge of old primer, and a scrape that
// runs out of it along the way of the hit. All in the shell's own space, on a ball of radius 1.
uniform int dent_count = 0;
// Where, and how large.
uniform vec4 dents[12];
// The way of the scrape, and its length.
uniform vec4 dent_ways[12];

// The least size that splits the plating.
const float DENT_SPLITS = 0.30;

// x bare metal, y the chipped edge, z how deep, w a split that lets the sky in. `push` is how far the surface leans, in the
// shell's own space.
vec4 ball_dents(vec3 n, out vec3 push) {
	push = vec3(0.0);
	vec4 seen = vec4(0.0);
	for (int i = 0; i < dent_count; i++) {
		vec3 at = dents[i].xyz;
		float ahead = dot(n, at);
		if (ahead < 0.45) {
			continue;
		}
		vec3 off = n - at * ahead;
		vec3 way = dent_ways[i].xyz;
		float run = max(dent_ways[i].w, 0.0001);
		float gone = clamp(dot(off, way) / run, 0.0, 1.0);
		vec3 rest = off - way * gone * run;
		float wide = dents[i].w * mix(1.0, 0.16, sqrt(gone));
		// Beaten, not stamped: the foot of a dent is crooked.
		float torn = sin(n.x * 9.0 + float(i) * 2.1) * sin(n.y * 8.0 + n.z * 10.0) * 0.20;
		float r = length(rest) / wide + torn;
		float aa = clamp(fwidth(r), 0.02, 0.3);
		float bare = 1.0 - smoothstep(0.84 - aa, 0.84 + aa, r);
		float edge = (1.0 - smoothstep(1.0 - aa, 1.0 + aa, r)) * (1.0 - bare);
		float deep = 1.0 - smoothstep(0.0, 0.8, r);
		// The split: four crooked arms from the middle of the blow, wide at their root.
		float split = 0.0;
		if (dents[i].w > DENT_SPLITS) {
			vec3 side = normalize(cross(at, abs(at.y) < 0.8 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
			vec2 flat_at = vec2(dot(off, side), dot(off, cross(at, side))) / dents[i].w;
			float far = length(flat_at);
			float turn = atan(flat_at.y, flat_at.x) + float(i) * 1.7 + 0.45 * sin(far * 9.0 + float(i));
			float arm = far * abs(sin(turn * 2.0)) * 0.5;
			float half_wide = 0.15 * (1.0 - smoothstep(0.1, 0.72 + 0.22 * sin(turn), far));
			split = (1.0 - smoothstep(half_wide - aa * 0.35, half_wide + aa * 0.35, arm)) * step(0.004, half_wide);
		}
		seen = max(seen, vec4(bare, edge, deep, split));
		push += rest / max(length(rest), 0.0001) * smoothstep(0.0, 0.45, r) * (1.0 - smoothstep(0.55, 1.05, r));
	}
	seen.y *= 1.0 - seen.x;
	return seen;
}
