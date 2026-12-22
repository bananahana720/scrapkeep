#ifndef STILL_LAKE
#define STILL_LAKE

// What moves the still lake, shared by the water and by the lamps that hang over it. src/presentation/still_lake.gd
// fills these in. Times are seconds on the lake's own clock.
uniform float clock = 0.0;
// The ball's way over the water, the newest point first: x, z, when it was there, its speed. Speed 0 parts two ways.
uniform vec4 way[48];
uniform int way_count = 0;
// x, z, when it began, how hard.
uniform vec4 rings[12];
// Metres a second, metres between crests, seconds to die away, seconds the water shivers behind the front.
uniform vec4 ring_kind[12];
uniform int ring_count = 0;

const float WAKE_SECONDS = 4.0;

// Crossing small waves, for water that has been stirred. `pixel` is how many metres one pixel covers.
vec2 lake_chop(vec2 at, float pixel) {
	vec2 slope = vec2(0.0);
	float turn = 0.4;
	float size = 2.1;
	vec2 bent = at;
	for (int i = 0; i < 6; i++) {
		vec2 along = vec2(cos(turn), sin(turn));
		float k = 6.2832 / size;
		float wave = dot(bent, along) * k + clock * sqrt(9.8 * k) * (mod(float(i), 2.0) < 0.5 ? 1.0 : -1.0);
		slope += along * cos(wave) * exp(-0.5 * k * k * pixel * pixel * 0.35);
		bent += along.yx * sin(wave) * size * 0.11;
		turn += 2.4;
		size *= 0.67;
	}
	return slope * 0.42;
}

// A short train of waves whose middle lies `off` metres away.
float lake_train(float off, float width, float crest, float pixel) {
	float k = 6.2832 / crest;
	return exp(-off * off / (width * width)) * cos(k * off) * exp(-0.5 * k * k * pixel * pixel * 0.35);
}

// Slope of the surface at a place, and in z how much of it is torn into white water.
vec3 lake_stir(vec2 at, float pixel) {
	vec2 slope = vec2(0.0);
	float torn = 0.0;
	float rough = 0.0;

	// The nearest point of the way the ball came.
	float nearest = 1e9;
	vec2 out_way = vec2(0.0);
	float age = 1e9;
	float speed = 0.0;
	for (int i = 0; i + 1 < way_count; i++) {
		vec4 a = way[i];
		vec4 b = way[i + 1];
		if (b.w <= 0.0) {
			continue;
		}
		vec2 ab = b.xy - a.xy;
		float u = clamp(dot(at - a.xy, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
		vec2 off = at - a.xy - ab * u;
		float far = dot(off, off);
		if (far < nearest) {
			nearest = far;
			out_way = off;
			age = clock - mix(a.z, b.z, u);
			speed = mix(max(a.w, b.w), b.w, u);
		}
	}
	if (age < WAKE_SECONDS) {
		float side = sqrt(nearest);
		vec2 away = out_way / max(side, 0.05);
		float fast = smoothstep(3.0, 16.0, speed);
		float spread = mix(1.8, 5.2, smoothstep(4.0, 34.0, speed));
		float front = 0.7 + spread * age;
		float left = pow(max(1.0 - age / WAKE_SECONDS, 0.0), 1.4);
		slope += away * lake_train(side - front, 0.55 + 0.5 * age, 1.1 + 0.5 * age, pixel) * 0.42 * fast * left;
		slope += away * lake_train(side - front * 0.62, 0.5 + 0.35 * age, 0.9 + 0.3 * age, pixel) * 0.24 * fast * left;
		float inside = 1.0 - smoothstep(front * 0.8, front + 0.6, side);
		rough += inside * fast * left * mix(0.55, 0.2, clamp(side / front, 0.0, 1.0));
		torn = (1.0 - smoothstep(0.25, 0.85 + 0.5 * age, side)) * fast * (1.0 - smoothstep(0.15, 1.3, age));
	}

	for (int i = 0; i < ring_count; i++) {
		vec4 ring = rings[i];
		vec4 kind = ring_kind[i];
		vec2 off = at - ring.xy;
		float far = max(length(off), 0.05);
		float t = clock - ring.z;
		float behind = t - far / kind.x;
		float left = ring.w * exp(-t / kind.z) * smoothstep(0.0, 0.12, t);
		slope += off / far * lake_train(far - kind.x * t, kind.y * 1.25, kind.y, pixel) * left;
		if (kind.w > 0.0 && behind > 0.0) {
			rough += ring.w * 0.6 * exp(-behind / kind.w) * smoothstep(0.0, 0.25, behind);
		}
	}
	if (rough > 0.004) {
		slope += lake_chop(at, pixel) * min(rough, 0.6);
	}
	return vec3(slope, torn);
}

// How far a lamp has swung off its string, in radians round x and z. A ring that passes below sets it going.
vec2 lamp_swing(vec2 at, float phase) {
	vec2 lean = vec2(sin(clock * 0.83 + phase * 6.2832), sin(clock * 0.71 + phase * 17.0)) * 0.035;
	for (int i = 0; i < ring_count; i++) {
		if (ring_kind[i].w <= 0.0) {
			continue;
		}
		vec2 off = at - rings[i].xy;
		float far = max(length(off), 0.5);
		float since = clock - rings[i].z - far / ring_kind[i].x;
		if (since > 0.0) {
			lean += off / far * rings[i].w * 1.9 * exp(-since * 1.1) * sin(since * (4.6 + phase * 1.3));
		}
	}
	return lean;
}
#endif
