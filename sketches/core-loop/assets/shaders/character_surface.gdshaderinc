// One surface for everything that is alive or built by hand: fur, worn gear, wet eyes, thick glass.
// The character_*.gdshader files are thin users of this file.

float chr_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 chr_hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

// Two cells that share a corner must feed the hash the same number, rounded the same way.
vec2 chr_next(vec2 cell, vec2 corner) {
	return floor(cell + corner + 0.5);
}

float chr_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(chr_hash(i), chr_hash(chr_next(i, vec2(1.0, 0.0))), f.x),
			mix(chr_hash(chr_next(i, vec2(0.0, 1.0))), chr_hash(chr_next(i, vec2(1.0))), f.x), f.y);
}

// ---- cabin lamp ---------------------------------------------------------
// One bare bulb close by, for surfaces that share its model space. Costs no light in the scene.
vec3 chr_lamp(vec3 at, vec3 n, vec3 bulb, vec3 glow) {
	vec3 to = bulb - at;
	float far = dot(to, to);
	return glow * clamp(dot(n, to) / sqrt(max(far, 0.0001)) * 0.8 + 0.2, 0.0, 1.0) / (1.0 + far * 2.5);
}

// The thin bright line the same bulb draws along whatever turns up towards it and away from the eye.
float chr_edge(vec3 n, vec3 v, float upward) {
	return pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.5) * smoothstep(-0.1, 0.7, upward);
}

// ---- the opening in a round shell -----------------------------------------
// It always faces the eye. 1 in its middle, 0 at the outline of the shell, below 0 behind the middle of the ball.
const float CHR_OPENING = 0.64;

float chr_facing(vec3 from_middle, vec3 eye_way, float radius) {
	float along = dot(from_middle, eye_way);
	vec3 across = from_middle - eye_way * along;
	float near = sqrt(max(0.0, 1.0 - dot(across, across) / (radius * radius)));
	return along > 0.0 ? near : -near;
}

// Whoever sits in the shell stays in it: ears and tail bend along its inside before they would touch it.
// `limit` is how far from the middle of the ball anything may come (0: sits in no shell). Returns the vertex.
vec3 chr_inside(vec3 vertex, mat4 model, vec3 ball, float limit) {
	vec3 out_way = (model * vec4(vertex, 1.0)).xyz - ball;
	float far = length(out_way);
	float free_to = limit * 0.9;
	if (limit <= 0.0 || far <= free_to) {
		return vertex;
	}
	float room = limit - free_to;
	float held = free_to + room * (1.0 - exp((free_to - far) / room));
	vec3 shift = out_way * (held / far - 1.0);
	return vertex + shift * mat3(model) / dot(model[0].xyz, model[0].xyz);
}

// ---- fur ----------------------------------------------------------------
// flow map: RG = comb direction in tangent space, B = hair length / CHR_FUR_MAX, A = open sky.
const float CHR_FUR_MAX = 0.064;

struct ChrHair {
	vec3 offset;
	vec3 strand;
};

// Where a shell at height h (0 root, 1 tip) stands, and which way the hair runs there.
ChrHair chr_hair(vec4 flow, float h, vec3 n, vec3 t, vec3 b, vec3 drift) {
	vec2 comb = flow.rg * 2.0 - 1.0;
	float lean = min(length(comb), 0.96);
	vec3 along = t * comb.x + b * comb.y;
	float rise = sqrt(1.0 - lean * lean);
	float len = flow.b * CHR_FUR_MAX;
	drift -= n * min(dot(drift, n), 0.0);  // wind lays hair along the skin, never into it
	ChrHair hair;
	hair.offset = (n * h * mix(0.55, rise, h) + along * h * h * 0.9 + drift * h * h) * len;
	hair.strand = normalize(n * mix(0.9, rise * 0.6, h) + along * (0.25 + h) + drift * h);
	return hair;
}

float chr_strands(vec2 at, float h, float seed, float cut) {
	vec2 cell = floor(at);
	vec2 r = chr_hash2(cell + seed);
	float tall = 0.50 + 0.50 * chr_hash(cell + seed + 7.7);
	float thick = 0.60 * sqrt(max(0.0, 1.0 - h / tall));
	float d = length(at - cell - 0.5 - (r - 0.5) * 0.45);
	return thick - d + cut;
}

// x: how much hair covers this spot (0.5 is the edge), y: a tone per hair, 0..1.
// Hairs that get thinner than a pixel join into locks, so fur far away keeps an edge and stays still.
vec2 chr_fur(vec2 metres, float h, float strand) {
	vec2 q = metres / strand;
	float px = max(length(dFdx(q)), length(dFdy(q)));
	float level = max(0.0, log2(max(px, 0.001) * 1.7));
	float k = floor(level);
	float coarser = floor(k + 1.5);
	float part = smoothstep(0.55, 0.95, level - k);
	vec2 lock_cell = floor(q / 5.0);
	vec2 lock_at = (lock_cell + 0.5 + (chr_hash2(lock_cell) - 0.5) * 0.6) * 5.0;
	q = mix(q, lock_at, 0.34 * h * h);
	vec2 a = q / exp2(k);
	float hair = mix(chr_strands(a, h, k * 3.1, 0.0), chr_strands(a * 0.5, h, coarser * 3.1, 0.0), part);
	float tone = mix(chr_hash(floor(a) + k * 3.1), chr_hash(floor(a * 0.5) + coarser * 3.1), part);
	return vec2(clamp(0.5 + hair * 2.0, 0.0, 1.0), mix(tone, chr_hash(lock_cell), 0.45));
}

vec3 chr_fur_diffuse(vec3 n, vec3 l, vec3 v, vec3 strand, float depth) {
	float wrap = clamp((dot(n, l) + 0.30) / 1.30, 0.0, 1.0);
	float across = sqrt(max(0.0, 1.0 - pow(dot(strand, l), 2.0)));
	float through = pow(clamp(dot(v, -l) * 0.5 + 0.5, 0.0, 1.0), 5.0) * clamp(dot(n, l) + 0.75, 0.0, 1.0);
	return vec3(wrap * mix(0.72, 1.0, across)) * mix(0.55, 1.0, depth) + vec3(1.0, 0.72, 0.45) * through * depth * 0.45;
}

// Two streaks along the hair: a clear one from its surface, a wider one tinted by its colour.
vec3 chr_fur_shine(vec3 n, vec3 l, vec3 v, vec3 strand, vec3 tint, float depth) {
	vec3 half_way = normalize(l + v);
	float a = dot(normalize(strand + n * 0.08), half_way);
	float b = dot(normalize(strand - n * 0.18), half_way);
	float s1 = pow(max(0.0, 1.0 - a * a), 40.0);
	float s2 = pow(max(0.0, 1.0 - b * b), 9.0);
	return (vec3(0.045) * s1 + tint * 0.16 * s2) * clamp(dot(n, l) * 1.4 + 0.25, 0.0, 1.0) * depth;
}

// ---- eye ----------------------------------------------------------------
struct ChrEye {
	vec3 colour;
	float iris;
	float rim;
};

// p: angle from the front of the eye in radians (x right, y up). slope: view direction over the surface.
ChrEye chr_eye(vec2 p, vec2 slope, vec3 pale, vec3 deep, vec3 white, float iris_r, vec2 pupil, float painted) {
	ChrEye e;
	float r0 = length(p);
	float in_cornea = 1.0 - smoothstep(iris_r * 0.86, iris_r * 1.10, r0);
	vec2 q = p - slope * 0.26 * in_cornea;
	float r = length(q);
	float a = atan(q.y, q.x);
	float fibre = chr_noise(vec2(a * 13.0 + 40.0, r * 5.0)) * 0.6 + chr_noise(vec2(a * 34.0 + 80.0, r * 9.0)) * 0.4;
	float t = clamp(r / iris_r, 0.0, 1.0);
	vec3 iris = mix(deep * 1.25, pale, smoothstep(0.18, 0.62, t)) * (0.62 + 0.76 * fibre);
	iris = mix(iris, deep, smoothstep(0.66, 0.98, t) * 0.85);
	vec3 flat_iris = mix(mix(deep, pale, 0.55), pale, smoothstep(0.52, 0.55, t));
	flat_iris = mix(flat_iris, deep, smoothstep(0.80, 0.83, t));
	iris = mix(iris, flat_iris, painted);
	float hole = length(q / pupil);
	iris *= smoothstep(0.90, 1.16, hole);
	float out_iris = smoothstep(iris_r * 0.93, iris_r * 1.05, r);
	vec3 ball = mix(white * 0.72, white, smoothstep(iris_r, iris_r * 1.5, r0));
	ball *= mix(vec3(1.0), vec3(0.62, 0.36, 0.30), smoothstep(1.05, 1.55, abs(p.x)));
	e.colour = mix(iris, ball, out_iris);
	e.colour *= mix(1.0, 0.50, smoothstep(0.40, 0.95, p.y));
	e.iris = 1.0 - out_iris;
	e.rim = in_cornea;
	return e;
}
