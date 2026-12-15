shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 danger : source_color;
instance uniform vec3 mast;
instance uniform vec3 drum;
instance uniform float charge_radius;
instance uniform vec3 orbit; // mid-radius, signed radians per second, remaining turn
// Local X lies along the damage spoke. Z is tangent to the sweep.
instance uniform vec3 sweep; // half length, floor height, direction
instance uniform vec4 pulse; // wind-up, seconds live (negative before strike), motion clock, intensity
varying vec2 strip;
varying float energy;

float noise1(float n) {
	return fract(sin(n * 91.73) * 12345.67);
}

// Feed the charge across the deck, wind it around the drum, then fork it to the floor.
vec3 strand(float family, float k, float t, out float width, out float gain) {
	float charge = pulse.x;
	bool live = pulse.y >= 0.0;
	float clock = pulse.z;
	float bow = sin(PI * t);
	float kick = live && clock > 0.0 ? 1.0 - smoothstep(0.0, 0.18, pulse.y) : 0.0;
	float spin = sweep.z * clock;
	if (family < 0.5) {
		float a = 12.0 * t - spin * 5.0 + k * TAU / 3.0;
		float turn = 0.08 + 0.65 * bow;
		float flow = fract(1.8 * t - clock * 1.8 + k / 3.0);
		width = (k < 0.5 ? 0.55 : 0.28) * (0.5 + charge * 0.5);
		gain = (0.48 + 0.9 * pow(flow, 4.0)) * (live ? 0.30 : 0.09 + 0.28 * charge);
		vec3 p = mix(mast, drum + vec3(0.0, 0.45, 0.0), t);
		float raised = smoothstep(6.0, 9.5, -sweep.y);
		p.y += (live ? 2.0 : mix(1.9 + charge * 1.75, 2.1, raised)) * bow;
		return p + vec3(cos(a), 0.35 * sin(a), sin(a)) * turn;
	}
	if (family < 1.5) {
		float a = t * TAU + spin * 3.0 + k * TAU / 3.0;
		float r = 1.55 + kick * (0.5 + k * 0.5);
		float y = (k - 1.0) * 0.43 + sin(a * 2.0 + k) * 0.18;
		width = 0.23;
		gain = (0.32 + 0.4 * kick) * smoothstep(0.0, 0.13, bow);
		return drum + vec3(cos(a) * r, y, sin(a) * r);
	}
	if (family < 2.5) {
		float x = (k - 2.0) * 0.5;
		float ripple = sin(27.0 * t + k * 2.3 - clock * 14.0);
		float jitter = noise1(k * 33.0 + floor(t * 24.0 + 0.5)) - 0.5;
		vec3 p = mix(drum + vec3(1.2 * x, -0.32, 0.0), vec3(x * sweep.x, sweep.y + 0.09, 0.0), t);
		p += vec3(0.38 * jitter, 0.43 * jitter + 0.12 * ripple, -sweep.z * (0.60 + 0.18 * ripple)) * bow;
		width = 0.21 + 0.14 * kick + 0.07 * bow;
		gain = 0.46 + 0.1 * ripple + 0.29 * kick;
		return p;
	}
	if (family < 3.5) {
		width = 0.88 + 0.38 * kick;
		gain = 2.35 + kick;
		return vec3((t * 2.0 - 1.0) * sweep.x, sweep.y + 0.12, 0.0);
	}
	// Iron filings draw into the magnet, then spit out of the passing contact line.
	float seed = noise1(k + 17.0);
	float age = fract(clock * (1.1 + seed) + noise1(k + 1.0));
	float trail = age - t * 0.115;
	if (family > 4.5) {
		// A spray converges on the powered winch even when its magnet is behind the hull.
		float a = k * 2.4 + spin * 1.8 + trail * 0.7;
		float radius = live ? 0.15 + age * 1.5 + (1.0 - t) * kick : 0.24 + (1.0 - trail) * (1.4 + seed * 1.8);
		width = (0.075 + 0.12 * seed) * (1.0 - 0.65 * t);
		gain = live ? (1.0 - age) * (0.4 + 1.6 * kick) : 0.35 * age * (1.0 - charge);
		return mast + vec3(cos(a), seed * 1.35 - 0.55, sin(a)) * radius;
	}
	if (live) {
		// Emit from where the spoke was, so filings trail the actual curve at every radius.
		float life = 0.24 + 0.30 * noise1(k + 8.0);
		age = fract(pulse.y / life + noise1(k + 1.0));
		float dt = age * life;
		float flight = max(0.0, age - 0.32 * t);
		float x = (2.0 * seed - 1.0) * sweep.x;
		if (k < 48.0) {
			x *= 0.18;
		}
		float r = orbit.x + x;
		float turn = -orbit.y * dt;
		// A fan of incandescent filings leaves the shoe along the old spoke.
		r += (seed - 0.5) * 8.2 * flight;
		float skid = flight * (1.45 + 3.65 * noise1(k + 6.0));
		width = (0.12 + seed * 0.095) * (1.0 - 0.88 * t);
		gain = clock > 0.0 && pulse.y >= dt ? 2.75 * (1.0 - age * age) : 0.0;
		return vec3(cos(turn) * r - orbit.x + sin(turn) * sweep.z * skid,
			sweep.y + 0.12 + flight * (1.0 - flight) * (3.6 + 10.4 * noise1(k + 2.0)),
			sin(turn) * r - cos(turn) * sweep.z * skid);
	}
	// Accelerate the iron filings into the drum as the ring closes.
	age = fract(clock * (0.6 + 0.45 * seed + 0.85 * charge * charge) + noise1(k + 1.0));
	trail = age - t * (0.18 + 0.14 * seed);
	float a = k * 2.40 + trail * sweep.z * 0.48;
	float r = mix(charge_radius + 1.25 + seed, 1.18, trail);
	width = (0.11 + seed * 0.105) * (1.0 - t * 0.85);
	gain = smoothstep(0.28, 0.64, charge) * (0.5 + charge * 1.6) * smoothstep(0.0, 0.55, age) * (1.0 - t * 0.5);
	return drum + vec3(cos(a), 1.75 * (seed - 0.5), sin(a)) * r;
}

void vertex() {
	strip = vec2(2.0 * VERTEX.x - 1.0, VERTEX.z);
	vec4 pos;
	if (pulse.y < 0.0 && ((UV.x > 1.5 && UV.x < 3.5) || UV.x > 6.5 || (UV.x == 4.0 && VERTEX.y >= 56.0))) {
		// Collapse the unused discharge, contact line and flare before rasterization.
		pos = vec4(0.0, 0.0, -1.0, 1.0);
		energy = 0.0;
	} else if (UV.x > 0.5 && UV.x < 1.5 && charge_radius > 0.0) {
		// The three coils join into one inclined ring. Keep its open centre readable from above.
		float turn = TAU * (VERTEX.x + VERTEX.y) / 3.0;
		float a = turn + sweep.z * pulse.z * 0.85;
		float tooth = pow(max(0.0, cos(6.0 * turn)), 6.0);
		float draw = smoothstep(0.24, 0.57, pulse.x) * (1.0 - smoothstep(0.58, 0.81, pulse.x));
		float width = 0.14 + 0.21 * pulse.x + (0.24 + 1.45 * draw) * tooth;
		float r = charge_radius + (1.45 * draw - 0.24) * tooth + strip.y * width;
		pos = MODELVIEW_MATRIX * vec4(drum, 1.0);
		pos.xyz += vec3(cos(a), 0.86 * sin(a), 0.51 * sin(a)) * r;
		energy = pulse.w * (0.63 + 0.95 * pulse.x + 0.6 * tooth) * smoothstep(0.15, 0.54, pulse.x);
	} else if (UV.x > 7.5) {
		// The light grazes the floor in front of the weld, bounded by the end of the committed sector.
		float r = orbit.x + strip.x * sweep.x;
		float reach = min(orbit.z, 4.2 / max(r, 0.1));
		float angle = sweep.z * reach * (strip.y * 0.5 + 0.5);
		pos = MODELVIEW_MATRIX * vec4(cos(angle) * r - orbit.x, sweep.y + 0.065, sin(angle) * r, 1.0);
		float pool = cos(2.0 * PI * strip.x);
		energy = pulse.w * (0.58 + 0.42 * pool * pool);
	} else if (UV.x > 6.5) {
		// The hot spot follows the centre of the committed spoke, even when the drum swings wide.
		pos = MODELVIEW_MATRIX * vec4(0.0, sweep.y + 0.18, 0.0, 1.0);
		float surge = pulse.z > 0.0 ? 1.0 - smoothstep(0.0, 0.21, pulse.y) : 0.0;
		pos.xy += strip * vec2(3.65, 2.12) * (1.0 + surge * 0.38);
		energy = pulse.w * (1.82 + surge);
	} else if (UV.x > 5.5) {
		// The last turn pulls the light off the bearing and into the drum.
		pos = MODELVIEW_MATRIX * vec4(drum, 1.0);
		pos.xy += strip * (2.1 + pulse.x * 0.85);
		pos.z += 0.35;
		energy = pulse.w * (pulse.y >= 0.0 ? 0.25 : 2.9 * smoothstep(0.40, 0.78, pulse.x));
	} else {
		float width, gain, other_width, other_gain;
		vec3 p = strand(UV.x, VERTEX.y, VERTEX.x, width, gain);
		vec3 next = strand(UV.x, VERTEX.y, VERTEX.x + 0.001, other_width, other_gain);
		pos = MODELVIEW_MATRIX * vec4(p, 1.0);
		vec2 tangent = (mat3(MODELVIEW_MATRIX) * (next - p)).xy;
		vec2 normal = vec2(-tangent.y, tangent.x) / max(length(tangent), 0.00001);
		pos.xy += normal * strip.y * width;
		energy = gain * pulse.w;
	}
	POSITION = PROJECTION_MATRIX * pos;
}

void fragment() {
	float d = UV.x > 5.5 ? length(strip) : abs(strip.y);
	float halo = pow(max(1.0 - d, 0.0), 2.5);
	float core = 1.0 - smoothstep(0.025, 0.19, d);
	if (UV.x > 7.5) {
		float fade = 0.5 - 0.5 * strip.y;
		float ends = 1.0 - smoothstep(0.78, 1.0, abs(strip.x));
		ALBEDO = vec3(0.86, 0.20, 0.035) * (energy * fade * fade * ends);
	} else if (UV.x > 6.5) {
		ALBEDO = energy * (vec3(2.8, 0.89, 0.13) * halo + vec3(3.6, 2.8, 1.4) * core);
	} else if (UV.x == 4.0 && pulse.y >= 0.0) {
		ALBEDO = energy * (vec3(2.9, 0.59, 0.055) * halo + vec3(2.1, 1.45, 0.38) * core);
	} else if (UV.x > 0.5 && UV.x < 1.5 && charge_radius > 0.0) {
		ALBEDO = energy * (vec3(2.5, 0.83, 0.05) * halo + vec3(1.7, 1.1, 0.38) * core);
	} else {
		ALBEDO = energy * (danger.rgb * halo * 2.6 + vec3(1.6, 0.86, 0.44) * core);
	}
}
