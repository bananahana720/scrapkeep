// The gauge's face: a brass plate with a slot, a shutter disc painted cream behind it, a needle, a heart under each end
// of the scale, the glass and what is left of the glass. `p` is measured in bezels: 1 is the rim, up is up.
#include "res://assets/shaders/instrument_light.gdshaderinc"
uniform sampler2D body : filter_linear_mipmap;
uniform sampler2D plates : filter_linear_mipmap;
uniform sampler2D glass : filter_linear_mipmap;
uniform float shutter = 1.0;
uniform float needle = 1.0;
uniform float held = 1.0;
uniform vec2 lost = vec2(0.0);
uniform float gift = 0.0;
uniform float low = 0.0;
uniform float crack = 0.0;
uniform float lamp = 0.5;
uniform float beds = 0.0;
uniform float plates_on = 0.0;
uniform float glow = 0.0;
uniform float wake = 1.0;
// The glass being changed: from 0 to 1 the old pane drops out of the bezel, from 1 to 2 a new one drops in.
uniform float pane = 0.0;

const float SWEEP = 2.0943951;
// The red field ends at the first quarter, whatever else the flag says.
const float RED = 0.25;
const vec2 SLOT = vec2(0.27, 0.775);
// The scale grows wider from its low end to its full one: where its inner edge runs at each.
const vec2 INNER = vec2(0.64, 0.27);
// The sign past each end of the scale, on the line of its middle: how far beside and under the middle, and half its width.
const vec3 LOW_SIGN = vec3(-0.485, -0.485, 0.110);
const vec3 FULL_SIGN = vec3(0.360, -0.430, 0.190);
// The heart in its own measure: the middle of its right lobe and how round that is, how round its tip is, and where the
// tip ends.
const vec3 LOBE = vec3(0.49, 0.38, 0.55);
const float ROUND = 0.12;
const float TIP = -1.02;

float hash1(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

// Distance to the nearest crack that runs out from where a stone hit, and the shard it lies in.
vec2 cracks(vec2 p, vec2 hit, float reach, float seed) {
	vec2 q = p - hit;
	float r = length(q);
	float a = atan(q.y, q.x) / TAU + 0.5;
	float best = 1.0;
	float shard = 0.0;
	for (int i = 0; i < 9; i++) {
		float k = float(i);
		float at = (k + 0.75 * hash1(k + seed)) / 9.0;
		at += (sin(r * 13.0 + k * 2.1) + 0.6 * sin(r * 31.0 + k * 5.7)) * 0.006;
		float d = abs(fract(a - at + 0.5) - 0.5) * TAU * r;
		float ends = reach * mix(0.35, 1.0, hash1(k * 3.7 + seed));
		best = min(best, d + max(0.0, r - ends) * 0.5);
		shard += step(at, a) * hash1(k + seed * 2.0 + 9.0);
	}
	for (int j = 1; j < 3; j++) {
		float at = reach * 0.27 * float(j) + 0.03 * sin(a * TAU * 5.0 + float(j) * 2.0);
		float gap = step(0.45, hash1(floor(a * 9.0) + float(j) * 17.0 + seed));
		best = min(best, abs(r - at) + (1.0 - gap) + step(reach, r));
	}
	return vec2(best, fract(shard) * step(r, reach));
}

float needle_mask(vec2 p, float turn, float soft, float grow) {
	vec2 way = vec2(sin(turn), cos(turn));
	float along = dot(p, way);
	float across = abs(dot(p, vec2(way.y, -way.x)));
	float wide = mix(0.052, 0.014, clamp((along + 0.05) / 0.80, 0.0, 1.0));
	wide = along < 0.0 ? 0.036 : wide;
	wide += grow;
	float m = smoothstep(wide + soft, wide - soft, across);
	// Next to no tail, so the hand has one end only.
	return m * smoothstep(-0.17 - grow, -0.15 - grow, along) * smoothstep(0.80 + grow, 0.77 + grow, along);
}

// Below zero inside a heart: two circles, and from each a straight flank down to the tip, all of it swollen by ROUND.
float heart(vec2 q) {
	q.x = abs(q.x);
	float tip = TIP + ROUND;
	float lobe = LOBE.z - ROUND;
	vec2 up = LOBE.xy - vec2(0.0, tip);
	float far = length(up);
	up /= far;
	float slant = lobe / far;
	float along = sqrt(1.0 - slant * slant);
	vec2 flank = up * along + vec2(up.y, -up.x) * slant;
	vec2 from_tip = q - vec2(0.0, tip);
	float way = dot(from_tip, flank);
	if (way < 0.0) {
		return length(from_tip) - ROUND;
	}
	if (way < far * along) {
		return dot(from_tip, vec2(flank.y, -flank.x)) - ROUND;
	}
	return length(q - LOBE.xy) - LOBE.z;
}

// Below zero on one of the two signs.
float on_sign(vec2 p) {
	vec3 at = p.x < 0.0 ? LOW_SIGN : FULL_SIGN;
	return heart((p - at.xy) / at.z);
}

// The plate is part of the casing, so nothing dark on the face is anything but lost health. Its signs tell the ends of the
// scale apart: an empty heart under the bad one, a full heart under the good one.
vec3 face_plate(vec2 p, float r, float soft, vec3 white) {
	vec3 metal = vec3(0.30, 0.175, 0.070) * white * (0.85 + 0.30 * p.y) * mix(0.45, 1.0, smoothstep(0.80, 0.70, r));
	float fine = soft / (p.x < 0.0 ? LOW_SIGN.z : FULL_SIGN.z);
	float d = on_sign(p);
	float inside = smoothstep(fine, -fine, d);
	vec3 seen = max(white, vec3(0.45));
	if (p.x > 0.0) {
		metal = mix(metal, vec3(0.012), smoothstep(0.14 + fine, 0.14 - fine, d));
		return mix(metal, vec3(0.86, 0.77, 0.57) * seen, inside);
	}
	// Only a line, with the bare plate in it: a dark filling would read as a heart of another colour, not as an empty one.
	// Once little is left the line is red.
	vec3 line = mix(vec3(0.012), vec3(0.95, 0.055, 0.02) * seen, low);
	return mix(metal, line, inside * smoothstep(-0.32 - fine, -0.32 + fine, d));
}

vec4 gauge(vec2 p) {
	vec2 flat_uv = vec2(p.x, -p.y);
	float r = length(p);
	float soft = max(fwidth(r), 0.002);
	vec4 out_c = vec4(0.0);
	if (beds > 0.0) {
		float sector = mod(atan(p.x, p.y) + TAU, TAU) / TAU * 6.0;
		vec4 plate = lit(plates, (flat_uv / 2.64 + 0.5) * 0.5, 0.0);
		float on = step(floor(sector) + 0.5, plates_on);
		// A bare bed is a dark bracket where the plate was torn off.
		plate.rgb *= mix(0.10, 1.0, on);
		plate.a *= mix(step(abs(r - 1.09), 0.045), 1.0, on);
		out_c = plate;
	}
	if (r > 1.09) {
		return vec4(to_screen(out_c.rgb), out_c.a);
	}
	vec4 b = lit(body, (flat_uv / 2.2 + 0.5) * 0.5, lamp);
	vec3 white = on_white(lamp);
	float turn = atan(p.x, p.y);
	float share = (turn + SWEEP) / (2.0 * SWEEP);
	b.rgb = mix(b.rgb, face_plate(p, r, soft, white), smoothstep(0.80 + soft, 0.80 - soft, r));
	float inner = mix(INNER.x, INNER.y, clamp(share, 0.0, 1.0));
	float in_slot = smoothstep(inner - soft, inner + soft, r) * smoothstep(SLOT.y + soft, SLOT.y - soft, r) * step(abs(turn), SWEEP);
	if (in_slot > 0.0) {
		float cut = soft / (r * 2.0 * SWEEP);
		// Little left: red with pale bars across it, as on a barrier, and a pale edge. It is told by its bars where red is
		// not to be told, so the bars stay wide enough for a small picture.
		float along = share * 2.0 * SWEEP * 0.52 / 0.150;
		float bar = smoothstep(0.5 + soft * 5.0, 0.5 - soft * 5.0, abs(fract(along + r * 1.9) - 0.5) * 2.0);
		float ends = step(shutter - 0.012, share);
		vec3 alarm = mix(vec3(0.80, 0.045, 0.015), vec3(1.0, 0.90, 0.72), max(bar, ends));
		vec3 cream = mix(vec3(0.86, 0.77, 0.57), alarm, low * step(share, RED));
		vec3 paint = mix(vec3(0.012), cream, smoothstep(shutter + cut, shutter - cut, share));
		float torn = step(lost.x, share) * step(share, lost.y) * step(0.0001, lost.y - lost.x);
		paint = mix(paint, vec3(0.42, 0.35, 0.25) * step(0.5, fract((p.x + p.y) * 11.0)), torn);
		paint = mix(paint, vec3(0.05) + 0.12 * step(0.5, fract((p.x - p.y) * 9.0)), step(held + 0.004, share));
		// Quarters are marked with long strokes and eighths with short ones, dark on the disc and pale where it is gone,
		// so that what is missing is as plain as what is left.
		float gone = step(shutter, share);
		float quarter = abs(fract(share * 4.0 + 0.5) - 0.5) / 4.0;
		float eighth = abs(fract(share * 8.0 + 0.5) - 0.5) / 8.0;
		float stroke = smoothstep(cut * 2.6, cut * 1.2, quarter) * step(0.60, r);
		stroke = max(stroke, smoothstep(cut * 1.8, cut * 0.8, eighth) * step(0.69, r));
		// Along the empty part runs the line of the scale, to its end at full.
		stroke = max(stroke, gone * smoothstep(0.735 - soft, 0.735 + soft, r));
		// The bad end is marked at all times, as on a fuel gauge, so that the dial tells which way is down.
		float zone = step(share, RED) * smoothstep(0.655 - soft, 0.655 + soft, r) * (1.0 - low * (1.0 - gone));
		paint = mix(paint, mix(vec3(0.80, 0.045, 0.015), vec3(1.0, 0.90, 0.72), bar) * mix(1.0, 0.30, gone), zone);
		stroke *= 1.0 - zone;
		paint = mix(paint, mix(vec3(0.02), vec3(0.46, 0.41, 0.31), gone), stroke);
		// The dial's edge throws its shadow on the disc behind it.
		float rim = min(r - inner, SLOT.y - r);
		float side = min(share, 1.0 - share) * 2.0 * SWEEP * r;
		float deep = smoothstep(0.0, 0.055, min(rim, side));
		float day = clamp(dot(white, vec3(0.6)), 0.0, 1.0);
		vec3 lit_paint = paint * white * mix(0.42, 1.0, deep) * (1.0 + gift * 1.2);
		// Luminous paint: in the dark the disc still shows.
		lit_paint += paint * (0.42 + 0.25 * glow) * (1.0 - day * 0.8);
		// The little that is left burns, by day too.
		lit_paint += paint * low * step(share, RED) * (1.0 - gone) * 0.55 * lamp;
		b.rgb = mix(b.rgb, lit_paint, in_slot);
	}
	float at = mix(-SWEEP, SWEEP, needle);
	float shade = needle_mask(p - vec2(0.025, -0.045), at, 0.03, 0.01);
	b.rgb *= 1.0 - 0.6 * shade * step(r, 0.84);
	float n = needle_mask(p, at, soft, 0.012);
	float edge = needle_mask(p, at, soft, 0.040);
	vec2 way = vec2(cos(at), -sin(at));
	float ridge = 0.72 + 0.28 * sign(dot(p, way));
	// Black steel with a light edge: to be seen on the cream disc and on the empty dial.
	b.rgb = mix(b.rgb, vec3(0.93, 0.88, 0.76) * max(white, vec3(0.42)), edge);
	b.rgb = mix(b.rgb, vec3(0.016, 0.018, 0.02) + 0.05 * white * ridge, n);
	float hub = smoothstep(0.125 + soft, 0.125 - soft, r);
	float dome = clamp(0.55 + dot(p / 0.125, vec2(-0.35, 0.55)), 0.05, 1.3);
	b.rgb = mix(b.rgb, vec3(0.62, 0.36, 0.13) * white * dome, hub);
	vec2 on_pane = p + vec2(0.0, 1.8 * (pane <= 1.0 ? pane * pane : pane - 2.0));
	float pane_r = length(on_pane);
	if (r < 0.84 && pane_r < 0.84) {
		vec4 g = lit(glass, (vec2(on_pane.x, -on_pane.y) / 2.2 + 0.5) * 0.5, 0.0);
		vec2 q = on_pane / 1.15;
		vec3 shine = g.rgb * 0.6 + mirror(vec3(q, sqrt(1.0 - dot(q, q))));
		if (crack > 0.01) {
			bool web = crack > 0.5;
			// Few cracks are hairlines that start at the rim and end before they reach the hand or the middle.
			vec2 c = web ? cracks(on_pane, vec2(0.30, 0.34), 0.25 + 1.15 * crack, 3.0)
				: vec2(cracks(on_pane, vec2(0.55, 0.60), 0.20 + 1.2 * crack, 3.0).x, 0.0);
			if (web) {
				vec2 c2 = cracks(on_pane, vec2(-0.42, -0.20), (crack - 0.45) * 0.9, 11.0);
				c = vec2(min(c.x, c2.x), fract(c.y + c2.y));
			}
			float thin = max(soft * 0.6, 0.005);
			float line = smoothstep(thin * 1.8, thin * 0.4, c.x);
			if (web) {
				shine *= 0.7 + 1.5 * c.y;
				b.rgb *= 1.0 - 0.10 * c.y;
			} else {
				line *= 0.7 * smoothstep(0.60, 0.70, r) * (1.0 - needle_mask(p, at, 0.02, 0.06));
			}
			// A crack never hides what is to be read: it is faint across the disc, the needle and the two signs.
			line *= mix(mix(0.62, 0.38, low), 0.16 * (1.0 - low), max(in_slot * step(share, shutter), n));
			line *= mix(0.25, 1.0, step(0.14, on_sign(p)));
			b.rgb = mix(b.rgb, white * 0.62 + 0.03, line);
		}
		// The cut edge of a pane on its way.
		b.rgb += shine + white * 0.55 * smoothstep(0.80, 0.83, pane_r) * step(0.001, pane);
	}
	b.rgb *= mix(0.55, 1.0, wake);
	out_c.rgb *= mix(0.55, 1.0, wake);
	return vec4(to_screen(mix(out_c.rgb * out_c.a, b.rgb, b.a) / max(0.001, max(out_c.a, b.a))), max(out_c.a, b.a));
}
