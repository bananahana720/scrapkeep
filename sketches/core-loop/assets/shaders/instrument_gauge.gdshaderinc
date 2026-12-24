// The gauge's face: a black dial with a slot, a shutter disc painted cream behind it, a needle, the glass
// and what is left of the glass. `p` is measured in bezels: 1 is the rim, up is up.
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

const float SWEEP = 2.35619449;
const vec2 SLOT = vec2(0.27, 0.775);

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
	wide = along < 0.0 ? 0.036 + 0.05 * smoothstep(-0.12, -0.2, along) : wide;
	wide += grow;
	float m = smoothstep(wide + soft, wide - soft, across);
	return m * smoothstep(-0.27 - grow, -0.25 - grow, along) * smoothstep(0.80 + grow, 0.77 + grow, along);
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
	float in_slot = smoothstep(SLOT.x - soft, SLOT.x + soft, r) * smoothstep(SLOT.y + soft, SLOT.y - soft, r) * step(abs(turn), SWEEP);
	if (in_slot > 0.0) {
		float cut = soft / (r * 2.0 * SWEEP);
		vec3 cream = mix(vec3(0.86, 0.77, 0.57), vec3(0.95, 0.10, 0.035), low);
		vec3 paint = mix(vec3(0.012), cream, smoothstep(shutter + cut, shutter - cut, share));
		float torn = step(lost.x, share) * step(share, lost.y) * step(0.0001, lost.y - lost.x);
		paint = mix(paint, vec3(0.42, 0.35, 0.25) * step(0.5, fract((p.x + p.y) * 11.0)), torn);
		paint = mix(paint, vec3(0.05) + 0.12 * step(0.5, fract((p.x - p.y) * 9.0)), step(held + 0.004, share));
		// Quarters are marked, so that half is half at a glance.
		float quarter = abs(fract(share * 4.0 + 0.5) - 0.5) / 4.0;
		paint = mix(paint, vec3(0.02), smoothstep(cut * 2.6, cut * 1.2, quarter) * step(0.60, r) * step(share, shutter));
		// The dial's edge throws its shadow on the disc behind it.
		float rim = min(r - SLOT.x, SLOT.y - r);
		float side = min(share, 1.0 - share) * 2.0 * SWEEP * r;
		float deep = smoothstep(0.0, 0.055, min(rim, side));
		float day = clamp(dot(white, vec3(0.6)), 0.0, 1.0);
		vec3 lit_paint = paint * white * mix(0.42, 1.0, deep) * (1.0 + gift * 1.2);
		// Luminous paint: in the dark the disc still shows.
		lit_paint += paint * (0.42 + 0.25 * glow) * (1.0 - day * 0.8);
		// The little that is left burns, by day too.
		lit_paint += paint * low * 0.55 * lamp;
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
	if (r < 0.84) {
		vec4 g = lit(glass, (flat_uv / 2.2 + 0.5) * 0.5, 0.0);
		vec2 q = p / 1.15;
		vec3 shine = g.rgb * 0.6 + mirror(vec3(q, sqrt(1.0 - dot(q, q))));
		if (crack > 0.01) {
			vec2 c = cracks(p, vec2(0.30, 0.34), 0.25 + 1.15 * crack, 3.0);
			if (crack > 0.55) {
				vec2 c2 = cracks(p, vec2(-0.42, -0.20), (crack - 0.45) * 0.9, 11.0);
				c = vec2(min(c.x, c2.x), fract(c.y + c2.y));
			}
			float thin = max(soft * 0.6, 0.005);
			float line = smoothstep(thin * 1.8, thin * 0.4, c.x);
			shine *= 0.7 + 1.5 * c.y;
			b.rgb *= 1.0 - 0.10 * c.y;
			// A crack never hides what is to be read: it is faint across the disc and the needle.
			line *= mix(0.62, 0.16, max(in_slot * step(share, shutter), n));
			b.rgb = mix(b.rgb, white * 0.62 + 0.03, line);
		}
		b.rgb += shine;
	}
	b.rgb *= mix(0.55, 1.0, wake);
	out_c.rgb *= mix(0.55, 1.0, wake);
	return vec4(to_screen(mix(out_c.rgb * out_c.a, b.rgb, b.a) / max(0.001, max(out_c.a, b.a))), max(out_c.a, b.a));
}
