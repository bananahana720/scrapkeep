#ifndef STILL_LAKE
#define STILL_LAKE

// What moves the still lake, shared by the water and by the lamps that hang over it. src/presentation/still_lake.gd
// fills these in. Times are seconds on the lake's own clock.
uniform float clock = 0.0;
// The ball's way over the water, the newest point first: x, z, when it was there, its speed. Speed 0 begins a new way.
uniform vec4 way[48];
uniform int way_count = 0;
// Where the ball last touched the water, how stirred it still is there (0 to 1), and how far round it is calm again.
uniform vec4 stirred = vec4(0.0);
// x, z, when it began, how hard.
uniform vec4 rings[12];
// Metres a second, metres the swell is long, seconds to die away, how far it swings the lamps above (0 to 1).
uniform vec4 ring_kind[12];
uniform int ring_count = 0;

const float WAKE_SECONDS = 4.0;

// Crossing small waves, for water that has been stirred. `pixel` is how many metres one pixel covers.
vec2 lake_chop(vec2 at, float pixel) {
	vec2 slope = vec2(0.0);
	float turn = 0.4;
	float size = 2.9;
	vec2 bent = at;
	for (int i = 0; i < 5; i++) {
		vec2 along = vec2(cos(turn), sin(turn));
		float k = 6.2832 / size;
		float wave = dot(bent, along) * k + clock * sqrt(9.8 * k) * (mod(float(i), 2.0) < 0.5 ? 1.0 : -1.0);
		slope += along * cos(wave) * exp(-0.5 * k * k * pixel * pixel * 0.35);
		bent += along.yx * sin(wave) * size * 0.11;
		turn += 2.4;
		size *= 0.67;
	}
	return slope * 0.17;
}

// A short train of waves whose middle lies `off` metres away.
float lake_train(float off, float width, float crest, float pixel) {
	float k = 6.2832 / crest;
	return exp(-off * off / (width * width)) * cos(k * off) * exp(-0.5 * k * k * pixel * pixel * 0.35);
}

// One smooth swell whose crest lies `off` metres away, still water before and behind it.
float lake_swell(float off, float size, float pixel) {
	float u = off / (size * 0.25);
	return u * exp(0.5 - 0.5 * u * u) * size / (size + 2.0 * pixel);
}

// Slope of the surface at a place, and in z how far it lies in what the ball itself has stirred (0 to 1).
vec3 lake_stir(vec2 at, float pixel) {
	vec2 slope = vec2(0.0);
	float rough = 0.0;
	// It heals from the ball outwards.
	float ball = distance(at, stirred.xy);
	float calm = stirred.w > 0.0 ? 1.0 - smoothstep(stirred.w - 3.0, stirred.w + 0.5, ball) : 0.0;

	// The nearest point of the way the ball came.
	float nearest = 1e9;
	vec2 out_way = vec2(0.0);
	float age = 1e9;
	float speed = 0.0;
	for (int i = 0; i + 1 < way_count; i++) {
		vec4 a = way[i];
		vec4 b = way[i + 1];
		if (a.w <= 0.0) {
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
			speed = mix(a.w, b.w, u);
		}
	}
	if (age < WAKE_SECONDS) {
		float side = sqrt(nearest);
		vec2 away = out_way / max(side, 0.05);
		float fast = smoothstep(3.0, 16.0, speed);
		float spread = max(1.8, speed * 0.36);
		float front = 0.7 + spread * age;
		float left = pow(max(1.0 - age / WAKE_SECONDS, 0.0), 2.0);
		slope += away * lake_train(side - front, 0.45 + 0.45 * age, 1.1 + 0.9 * age, pixel) * 0.32 * fast * left;
		// Only the narrow track of the ball itself stays rough, the water between it and the arms is smooth.
		rough += (1.0 - smoothstep(0.7, 1.4 + 0.9 * age, side)) * fast * left * 0.45;
	}

	slope *= 1.0 - calm;

	// Small waves break the lamps into dashes for 15 m around, and beyond that every lamp stays whole.
	rough += (1.0 - smoothstep(4.0, 15.0, ball)) * stirred.z * 0.26;

	// Ripples stand round a rolling ball, tight in front and at its sides. When it stops they run out.
	if (way_count > 0 && way[0].w > 0.0) {
		vec2 off = at - way[0].xy;
		float far = max(length(off), 0.05);
		float since = clock - way[0].z;
		vec2 ahead = way_count > 1 ? way[0].xy - way[1].xy : off;
		float front = dot(off / far, ahead / max(length(ahead), 0.01));
		float strong = smoothstep(0.4, 9.0, way[0].w) * exp(-since * 1.3) * mix(0.35, 1.0, smoothstep(-0.7, 0.5, front)) * (1.0 - calm);
		float out_m = max(far - 1.0 - since * 2.6, 0.0);
		float k = 6.2832 / (0.75 + 0.12 * far);
		slope += off / far * sin(k * (far - since * 2.6)) * exp(-out_m / 3.6) * exp(-0.5 * k * k * pixel * pixel * 0.35) * 0.30 * strong;
	}

	rough *= 1.0 - calm;
	float near = max((1.0 - smoothstep(11.0, 17.0, ball)) * min(stirred.z * 2.0, 1.0), min(rough * 2.5, 1.0)) * (1.0 - calm);

	for (int i = 0; i < ring_count; i++) {
		vec4 ring = rings[i];
		vec4 kind = ring_kind[i];
		vec2 off = at - ring.xy;
		float far = max(length(off), 0.05);
		float t = clock - ring.z;
		float left = ring.w * exp(-t / kind.z) * smoothstep(0.0, 0.12, t);
		slope += off / far * lake_swell(far - kind.x * t, kind.y, pixel) * left;
	}
	if (rough > 0.004) {
		slope += lake_chop(at, pixel) * min(rough, 0.6);
	}
	return vec3(slope, near);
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
			lean += off / far * rings[i].w * ring_kind[i].w * 1.9 * exp(-since * 1.1) * sin(since * (4.6 + phase * 1.3));
		}
	}
	return lean;
}
#endif
