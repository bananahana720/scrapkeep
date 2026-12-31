// Matches ImpactLook.Form. Each cut has a different outline in monochrome.
const int SPARK = 1;
const int ICE = 2;
const int SLAG = 3;
const int SLAM = 4;
const int FRACTURE = 5;
const int SPLINTER = 6;
const int RUBBLE = 7;

instance uniform int form = 0;
instance uniform vec4 accent : source_color = vec4(1.0);

float cut_hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// Every family is drawn by how it moves and thins out, never by an outline round it.
vec4 cut_fragment(vec2 p, float t, float variation, float brightness) {
	vec3 rim = accent.rgb * 1.5;
	vec3 core = mix(rim, vec3(2.8, 2.7, 2.5), brightness);
	float body;
	float glow = 0.0;
	if (form == SPARK) {
		// A short discharge that jumps to a new course a few times before it dies. It stays rooted where it bit.
		float u = (1.0 - p.y) * 0.5;
		float cell = u * 6.0;
		float own = floor(variation * 97.0) + floor(t * 5.0) * 13.0;
		float bend = mix(cut_hash(floor(cell) + own), cut_hash(floor(cell) + 1.0 + own), fract(cell)) * 2.0 - 1.0;
		float off = abs(p.x - bend * 0.62 * smoothstep(0.0, 0.2, u));
		body = (1.0 - smoothstep(0.04, 0.13, off)) * (1.0 - u * u);
		glow = pow(max(0.0, 1.0 - off * 1.7), 2.0) * 0.35 * (1.0 - smoothstep(0.55, 0.95, u)) * (1.0 - smoothstep(0.75, 1.0, abs(p.x)));
	} else if (form == ICE) {
		// A sliver of clear ice: one lit side, one dark, a bright spine.
		float width = min((1.0 - p.y) * 0.60, (1.0 + p.y) * 1.2);
		float off = abs(p.x) / max(0.01, width);
		body = (1.0 - smoothstep(0.86, 1.0, off)) * 0.85;
		vec3 side = p.x > 0.0 ? accent.rgb * 1.15 : accent.rgb * vec3(0.34, 0.52, 0.72);
		core = mix(side, vec3(1.8, 2.1, 2.4), 1.0 - smoothstep(0.04, 0.16, off));
		rim = core;
	} else if (form == SLAG) {
		// Drops of melt, round at the head, skinning over from the tail.
		float off = length(vec2(p.x / max(0.12, 0.62 - p.y * 0.40), p.y));
		body = 1.0 - smoothstep(0.72, 0.95, off);
		core = mix(vec3(3.2, 1.9, 0.62), vec3(0.11, 0.05, 0.03), clamp(t * 1.25 - 0.15 + p.y * 0.35, 0.0, 1.0));
		rim = core;
	} else if (form == SLAM) {
		// Clods of the ground, lit from above.
		float x = 1.34 * p.x + (variation - 0.5) * 0.57 * p.y;
		float y = 1.06 * p.y + 0.13 * x;
		float edge = max(max(abs(y) + 0.41 * abs(x), abs(x) + 0.28 * y), 0.39 * x - y * 1.19);
		body = 1.0 - smoothstep(0.80, 0.95, edge);
		core = mix(vec3(0.105, 0.070, 0.046), vec3(0.32, 0.215, 0.130), smoothstep(-0.5, 0.6, p.y * -1.0 + 0.3 * x));
		rim = core;
	} else {
		// Metal lets go: a hair-thin flash that runs along the split.
		float width = min(1.0 - p.y, (1.0 + p.y) * 2.0) * 0.34;
		float off = abs(p.x) / max(0.01, width);
		body = 1.0 - smoothstep(0.35, 1.0, off);
		glow = pow(max(0.0, 1.0 - abs(p.x)), 3.0) * 0.25 * (1.0 - abs(p.y));
	}
	return vec4(mix(rim, core, body), max(body, glow));
}
