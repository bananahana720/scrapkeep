shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, skip_vertex_transform;

// Every short stroke of a fight: a straight streak, a lightning channel with its forks, a ring that runs out, a burst of
// sparks. Each has a hot core in a coloured sheath, turns its width to the eye and thins out toward its ends.
// An instance is told by its transform: origin = where it starts, first axis = the way to its end (a ring: its radius),
// second axis = seed, width in metres, age from 0 to 1.
uniform float white = 1.0;
const float KIND_LINE = 0.0;
const float KIND_ARC = 1.0;
const float KIND_RING = 2.0;
const float KIND_SPARK = 3.0;
const float KINKS = 6.0;
const float THINNEST_PX = 1.6;
// No stroke is wider than this share of the picture, so one that passes the camera cannot cover what is ahead.
const float WIDEST_SHARE = 0.0333;
// Lightning that comes this close to the lens is gone at x and whole at y, in metres.
const vec2 LENS = vec2(3.0, 5.0);
varying float side;
varying float body;
varying float gone;
varying float clear;
varying vec4 tint;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453) * 2.0 - 1.0;
}

// A line of straight pieces with sharp corners, as a channel in air has.
float kinked(float x, float seed) {
	float i = floor(x);
	return mix(hash(i + seed), hash(floor(i + 1.5) + seed), fract(x));
}

vec3 trunk(float t, vec3 from, vec3 span, vec3 a, vec3 b, float seed, float strike) {
	float far = length(span);
	float sway = min(1.2, far * 0.09) * min(1.0, t * (1.0 - t) * 6.0);
	// The channel stands; each new stroke down it only shakes the small kinks.
	float again = seed + strike * 31.0;
	vec2 off = vec2(kinked(t * KINKS, seed), kinked(t * KINKS, seed + 7.0)) * 0.8
		+ vec2(kinked(t * KINKS * 2.0, again + 13.0), kinked(t * KINKS * 2.0, again + 19.0)) * 0.4;
	return from + span * t + (a * off.x + b * off.y) * sway;
}

vec3 point(float kind, float branch, float t, vec3 from, vec3 span, vec3 a, vec3 b, float seed, float age) {
	if (kind == KIND_LINE) {
		return from + span * t;
	}
	if (kind == KIND_RING) {
		float turn = t * TAU;
		// It runs out fast and slows, as a shock does.
		float grown = 1.0 - 0.45 * (1.0 - age) * (1.0 - age);
		return from + vec3(cos(turn), 0.0, sin(turn)) * length(span) * grown * (1.0 + 0.004 * hash(floor(t * 24.0 + 0.5) + seed));
	}
	if (kind == KIND_SPARK) {
		float own = seed + branch * 17.0;
		vec3 way = normalize(vec3(hash(own), hash(own + 3.0) * 0.8 + 0.25, hash(own + 5.0)) + vec3(0.001));
		float reach = length(span) * (0.55 + 0.45 * abs(hash(own + 9.0)));
		float head = reach * (1.0 - (1.0 - age) * (1.0 - age) * 0.7);
		return from + way * max(0.0, head - (1.0 - t) * reach * mix(0.55, 0.15, age)) + vec3(0.0, -0.25 * age * age, 0.0);
	}
	float strike = floor(age * 3.0);
	if (branch < 0.5) {
		return trunk(t, from, span, a, b, seed, strike);
	}
	// A fork leaves the channel at a corner, keeps on forward and dies in the air.
	float own = seed + branch * 23.0;
	float start = floor((0.12 + 0.22 * branch) * KINKS) / KINKS;
	float turn = (hash(own) + 1.0) * PI;
	vec3 out_way = normalize(normalize(span) + (a * cos(turn) + b * sin(turn)) * mix(0.5, 0.9, abs(hash(own + 2.0))));
	float reach = min(3.0, length(span) * mix(0.14, 0.28, abs(hash(own + 4.0))));
	vec3 kink = (a * kinked(t * 4.0, own + 6.0) + b * kinked(t * 4.0, own + 8.0)) * reach * 0.12 * step(0.01, t);
	return trunk(start, from, span, a, b, seed, strike) + out_way * reach * t + kink;
}

void vertex() {
	float kind = UV2.x;
	float branch = UV2.y;
	vec3 from = MODEL_MATRIX[3].xyz;
	vec3 span = MODEL_MATRIX[0].xyz;
	float seed = MODEL_MATRIX[1].x;
	float wide = MODEL_MATRIX[1].y;
	float age = MODEL_MATRIX[1].z;
	vec3 along = normalize(span + vec3(0.0, 0.0001, 0.0));
	vec3 a = normalize(cross(along, abs(along.y) > 0.9 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0)));
	vec3 b = cross(along, a);
	float t = UV.x;
	vec3 here = (VIEW_MATRIX * vec4(point(kind, branch, t, from, span, a, b, seed, age), 1.0)).xyz;
	vec3 before = (VIEW_MATRIX * vec4(point(kind, branch, t - 0.02, from, span, a, b, seed, age), 1.0)).xyz;
	vec3 after = (VIEW_MATRIX * vec4(point(kind, branch, t + 0.02, from, span, a, b, seed, age), 1.0)).xyz;
	vec3 across = cross(after - before, here);
	across /= max(length(across), 0.00001);
	body = 1.0;
	if (kind == KIND_LINE) {
		wide *= mix(1.0, 0.35, t);
	} else if (kind == KIND_ARC) {
		wide *= branch < 0.5 ? mix(1.0, 0.6, t) : 0.5 * (1.0 - t);
		body = branch < 0.5 ? 1.0 : (length(span) < 2.5 ? 0.0 : 1.0 - smoothstep(0.35, 0.7, age));
	} else if (kind == KIND_RING) {
		// It thins as it runs out, and tears where it is thinnest.
		float torn = 0.5 + 0.5 * kinked(mod(t * 24.0, 24.0), seed + 40.0);
		wide *= mix(1.0, 0.35, age) * mix(0.55, 1.0, torn);
		body = mix(1.0, smoothstep(0.15, 0.55, torn), age);
	} else {
		wide *= t;
	}
	float deep = max(-here.z, 0.05);
	float metres_per_px = 2.0 * deep / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float drawn = clamp(wide, metres_per_px * THINNEST_PX, max(metres_per_px * THINNEST_PX, 2.0 * deep / PROJECTION_MATRIX[0][0] * WIDEST_SHARE));
	VERTEX = here + across * UV.y * drawn * 0.5;
	clear = kind == KIND_ARC ? smoothstep(LENS.x, LENS.y, length(here)) : 1.0;
	side = UV.y;
	tint = COLOR;
	gone = kind == KIND_RING ? 1.0 : t;
}

void fragment() {
	float off = abs(side);
	float core = 1.0 - smoothstep(0.05, 0.26, off);
	float sheath = pow(1.0 - off, 1.3);
	// A dark colour still gives light in its own hue: a stroke never draws a shadow round itself.
	vec3 matter = pow(tint.rgb, vec3(2.2));
	matter /= max(max(matter.r, max(matter.g, matter.b)), 0.02);
	ALBEDO = mix(matter * 1.3, matter * 0.6 + vec3(1.3), core * 0.85 * white);
	ALPHA = tint.a * clear * body * smoothstep(0.0, 0.06, gone) * max(core, sheath * 0.85);
}
