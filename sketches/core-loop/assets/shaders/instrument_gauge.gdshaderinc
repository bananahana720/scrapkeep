// The gauge's face: a brass plate with a window cut into it in the shape of a heart, cream paint that fills the
// window from below, the glass and what is left of the glass. `p` is measured in bezels: 1 is the rim, up is up.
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

// The window: half its width, or nearly, and how far its middle sits under the middle of the dial.
const float HEART = 0.64;
const float HEART_DOWN = 0.05;
// The heart in its own measure: the middle of its right lobe and how round that is, then its lowest and highest point.
const float ROUND = 0.12;
// The first scratch empties the top of the window down to here, and the last bit of life fills its tip up to there.
// Between the two the paint falls evenly.
const vec2 PLAIN = vec2(0.07, 0.93);
// How much health counts as the last bit, and how much is missing at the first scratch.
const float CRUMB = 0.005;
const vec3 LOBE = vec3(0.49, 0.38, 0.55);
const vec2 HEART_ENDS = vec2(-1.02, 0.93);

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

// Below zero inside a heart: two circles, and from each a straight flank down to the tip, all of it swollen by ROUND.
float heart(vec2 q) {
	q.x = abs(q.x);
	float tip = HEART_ENDS.x + ROUND;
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
	vec2 q = vec2(p.x, p.y + HEART_DOWN) / HEART;
	float from_edge = heart(q) * HEART;
	// The plate is part of the casing, so nothing dark on the face is anything but lost health.
	float plate_on = smoothstep(0.80 + soft, 0.80 - soft, r);
	vec3 metal = vec3(0.30, 0.175, 0.070) * white * (0.80 + 0.30 * p.y) * mix(0.45, 1.0, smoothstep(0.80, 0.70, r));
	// The window's edge is turned over: light above it, dark all round, so the whole heart shows however empty it is.
	metal *= 1.0 + 0.9 * smoothstep(0.075, 0.045, from_edge) * smoothstep(0.03, 0.045, from_edge) * clamp(0.4 + p.y, 0.0, 1.0);
	b.rgb = mix(b.rgb, mix(vec3(0.012), metal, smoothstep(0.035 - soft, 0.035 + soft, from_edge)), plate_on);
	// How high in the window, from 0 at the tip to 1 at the top, and how much health stands that high.
	float high = (q.y - HEART_ENDS.x) / (HEART_ENDS.y - HEART_ENDS.x);
	float steep = (1.0 - 2.0 * CRUMB) / (PLAIN.y - PLAIN.x);
	float share = CRUMB + (high - PLAIN.x) * steep;
	if (high < PLAIN.x) {
		steep = CRUMB / PLAIN.x;
		share = high * steep;
	} else if (high > PLAIN.y) {
		steep = CRUMB / (1.0 - PLAIN.y);
		share = 1.0 - (1.0 - high) * steep;
	}
	// The paint sloshes with whatever shakes the ball. In the middle it always stands at the truth, and close to either end
	// it lies still, so that it never fakes a loss or hides one.
	float level = shutter + clamp(needle - shutter, -0.12, 0.12) * q.x * 0.9 * smoothstep(0.0, 0.12, min(shutter, 1.0 - shutter));
	float in_slot = smoothstep(soft, -soft, from_edge);
	if (in_slot > 0.0) {
		float cut = steep * soft / (HEART * (HEART_ENDS.y - HEART_ENDS.x));
		// Little left: red with pale bars across it, as on a barrier, and a pale edge. It is told by its bars where red is
		// not to be told, so the bars stay wide enough for a small picture.
		float bar = smoothstep(0.5 + soft * 5.0, 0.5 - soft * 5.0, abs(fract((p.x + p.y) * 4.2) - 0.5) * 2.0);
		float ends = step(level - 0.025, share) * step(0.1, level);
		vec3 alarm = mix(vec3(0.80, 0.045, 0.015), vec3(1.0, 0.90, 0.72), max(bar * step(0.05, level), ends));
		vec3 cream = mix(vec3(0.86, 0.77, 0.57), alarm, low);
		vec3 paint = mix(vec3(0.012), cream, smoothstep(level + cut, level - cut, share));
		float torn = step(lost.x, share) * step(share, lost.y) * step(0.0001, lost.y - lost.x);
		paint = mix(paint, vec3(0.42, 0.35, 0.25) * step(0.5, fract((p.x + p.y) * 11.0)), torn);
		paint = mix(paint, vec3(0.05) + 0.12 * step(0.5, fract((p.x - p.y) * 9.0)), step(held + 0.004, share));
		// Where the paint is gone, a quarter, a half and three quarters are marked at both sides.
		float gone = step(level, share);
		float quarter = abs(fract(share * 4.0 + 0.5) - 0.5) / 4.0;
		float stroke = gone * smoothstep(cut * 1.6, cut * 0.6, quarter) * smoothstep(-0.13 - soft, -0.13 + soft, from_edge) * step(0.1, share) * step(share, 0.9);
		// Where the paint is gone, a line follows the window's edge: this much there is when it is full.
		stroke = max(stroke, gone * smoothstep(-0.042 - soft, -0.042 + soft, from_edge));
		paint = mix(paint, vec3(0.66, 0.58, 0.42), stroke);
		// The plate throws its shadow on what is behind it.
		float deep = max(smoothstep(0.0, 0.055, -from_edge), stroke);
		float day = clamp(dot(white, vec3(0.6)), 0.0, 1.0);
		vec3 lit_paint = paint * white * mix(0.42, 1.0, deep) * (1.0 + gift * 1.2);
		// Luminous paint: in the dark it still shows.
		lit_paint += paint * (0.42 + 0.25 * glow) * (1.0 - day * 0.8);
		// The little that is left burns, by day too.
		lit_paint += paint * low * (1.0 - gone) * 0.55 * lamp;
		b.rgb = mix(b.rgb, lit_paint, in_slot);
	}
	vec2 on_pane = p + vec2(0.0, 1.8 * (pane <= 1.0 ? pane * pane : pane - 2.0));
	float pane_r = length(on_pane);
	if (r < 0.84 && pane_r < 0.84) {
		vec4 g = lit(glass, (vec2(on_pane.x, -on_pane.y) / 2.2 + 0.5) * 0.5, 0.0);
		vec2 bulge = on_pane / 1.15;
		vec3 shine = g.rgb * 0.6 + mirror(vec3(bulge, sqrt(1.0 - dot(bulge, bulge))));
		if (crack > 0.01) {
			bool web = crack > 0.5;
			// Few cracks are hairlines that start at the rim and end before they reach the middle.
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
				line *= 0.7 * smoothstep(0.60, 0.70, r);
			}
			// A crack never hides what is to be read: it is faint across the paint.
			line *= mix(mix(0.62, 0.38, low), 0.16 * (1.0 - low), in_slot * step(share, level));
			b.rgb = mix(b.rgb, white * 0.62 + 0.03, line);
		}
		// The cut edge of a pane on its way.
		b.rgb += shine + white * 0.55 * smoothstep(0.80, 0.83, pane_r) * step(0.001, pane);
	}
	b.rgb *= mix(0.55, 1.0, wake);
	out_c.rgb *= mix(0.55, 1.0, wake);
	return vec4(to_screen(mix(out_c.rgb * out_c.a, b.rgb, b.a) / max(0.001, max(out_c.a, b.a))), max(out_c.a, b.a));
}
