// What lies on open ground: loose stones at three sizes, wheel tracks and ripples.
// Every mark fades into its own average by the size of the pixel on the ground,
// so nothing switches at a distance. Slopes are worked out, never differenced.
#ifndef SCRAPKEEP_GROUND_MARKS
#define SCRAPKEEP_GROUND_MARKS

vec4 ground_hash(vec2 cell) {
	vec4 v = fract(cell.xyxy * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	v += dot(v, v.wzxy + 33.33);
	return fract((v.xxyz + v.yzzw) * v.zywx);
}

// Value noise in x and its slope per unit of p in yz.
vec3 ground_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	float a = world_grain(cell);
	float b = world_grain(world_next(cell, vec2(1.0, 0.0)));
	float c = world_grain(world_next(cell, vec2(0.0, 1.0)));
	float d = world_grain(world_next(cell, vec2(1.0)));
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	return vec3(mix(mix(a, b, u.x), mix(c, d, u.x), u.y),
			du * vec2(mix(b - a, d - c, u.y), mix(c - a, d - b, u.x)));
}

struct Stones {
	float cover;   // Share of the pixel that is stone.
	vec3 color;    // Its stone, or the average of all of them where too small to see.
	vec2 slope;    // Added to the upward normal in x and z.
	float facet;   // 0 to 1: the broken faces differ in tone, the top is in between.
};

// One stone to a cell at most, always inside it. `density` is the share of cells that hold one.
// `pixel` is the size of a pixel on the ground in metres.
Stones ground_stones(vec2 p, float cell_m, float density, float pixel, float salt, mat3 kinds, float grain) {
	const mat2 TURN = mat2(vec2(0.806, 0.592), vec2(-0.592, 0.806));
	// kinds holds a dark, a common and a pale stone; this is their average by share.
	vec3 average = kinds * vec3(0.42, 0.34, 0.24);
	Stones s = Stones(0.0, average, vec2(0.0), 0.5);
	float detail = 1.0 - smoothstep(0.07, 0.24, pixel / cell_m);
	float mean = density * 0.085;
	s.cover = mean;
	if (detail <= 0.0 || density <= 0.0) {
		return s;
	}
	vec2 q = TURN * p / cell_m + salt;
	vec2 cell = floor(q);
	vec4 h = ground_hash(cell);
	vec4 k = ground_hash(cell + 41.7);
	float cover = 0.0;
	vec2 slope = vec2(0.0);
	// A stone cut by the edge of a patch fades and does not stop at a line.
	float there = smoothstep(h.x - 0.03, h.x + 0.03, density);
	if (there > 0.0) {
		vec2 off = q - cell - 0.5 - (h.yz - 0.5) * 0.3;
		float angle = k.x * TAU;
		vec2 axis = vec2(cos(angle), sin(angle));
		float radius = mix(0.10, 0.22, h.w * h.w);
		vec2 local = vec2(dot(off, axis), dot(off, vec2(-axis.y, axis.x)) * mix(1.05, 1.55, k.y)) / radius;
		// Five broken faces, each set in by its own amount. The furthest one a pixel
		// stands outside is the face it belongs to, so the rim is a polygon.
		vec4 e = ground_hash(cell + 87.3);
		float r = local.x / (0.72 + 0.4 * e.x);
		vec2 face = vec2(1.0, 0.0);
		float side = dot(local, vec2(0.309, 0.951)) / (0.66 + 0.45 * e.y);
		if (side > r) { r = side; face = vec2(0.309, 0.951); }
		side = dot(local, vec2(-0.809, 0.588)) / (0.62 + 0.5 * e.z);
		if (side > r) { r = side; face = vec2(-0.809, 0.588); }
		side = dot(local, vec2(-0.809, -0.588)) / (0.7 + 0.4 * e.w);
		if (side > r) { r = side; face = vec2(-0.809, -0.588); }
		side = dot(local, vec2(0.309, -0.951)) / (0.64 + 0.45 * k.z);
		if (side > r) { r = side; face = vec2(0.309, -0.951); }
		// The ground's own grain bites the rim, so no edge is ruled.
		r += (grain - 0.5) * 0.66 * detail;
		// Half broken, half worn round.
		r = mix(length(local) / 0.86, r, 0.35 + 0.6 * k.y);
		float soft = max(0.04, 0.7 * pixel / (cell_m * radius));
		cover = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, r);
		// A tilted crown and steep sides.
		bool flank = r > 0.45 + 0.2 * k.w;
		vec2 lean = flank ? face * 1.25 : (e.xy - 0.5) * 0.9;
		slope = (axis * lean.x + vec2(-axis.y, axis.x) * lean.y + (grain - 0.5) * 0.7) * cover;
		slope = transpose(TURN) * slope * there;
		cover *= there;
		vec3 own = k.w < 0.42 ? kinds[0] : (k.w < 0.76 ? kinds[1] : kinds[2]);
		// Dust settles round the base.
		own = mix(own, average, 0.55 * smoothstep(0.6, 1.0, r));
		s.color = mix(average, own * (0.82 + 0.36 * h.w), detail);
		float turned = k.y * TAU;
		s.facet = mix(0.5, flank ? 0.5 + 0.5 * dot(face, vec2(cos(turned), sin(turned))) : 0.68, detail);
	}
	s.cover = mix(mean, cover, detail);
	s.slope = slope * detail;
	return s;
}

#endif
