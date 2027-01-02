// What is painted inside a ground mark. ground_light.gdshader decides where a pixel sits in the
// zone; this decides what colour it is. Edit the look here.
//
//   kind      which way the zone fills (the #defines below)
//   p         metres from the zone's origin, world axes (x, z)
//   spot      world x, z of the surface under the pixel
//   along     metres down a street from its origin (0 for a disc)
//   across    metres off a street's middle line (0 for a disc)
//   u         0..1 along the way the zone fills; above 1.5 for kinds that do not fill
//   span      metres that u covers
//   share     0..1 filled; above 1.5 the zone is live and stays
//   d         signed metres to the zone's outline, negative inside, measured level
//   px        metres one screen pixel covers here
//   front     metres to a moving front, negative on it (RING_FRONT, SWEEP, HATCH)
//   ahead     1 where a sweep has still to pass
//   spot_px   how far `spot` moves over one pixel, to the right (xy) and down (zw)
//   half_m    metres from the outline to the zone's middle, at its narrowest
//   danger    a blow that hurts: its dark rim lies inside the outline, so nothing is drawn past it
// Returns the colour's share of the tone and of the dark rim: x light, y rim.

#define AREA 1
#define SHOT 2
#define LANE 3
#define SHOVE 4
#define LAMPLIT 10
#define RING_FRONT 5
#define SWEEP 6
#define DASHED 7
#define GATHER 8
#define HATCH 9

// Across the bars, seen from above.
const vec2 SLANT = vec2(0.90, -0.44);
// Metres from one slanted bar to the next.
uniform float bar_pitch = 1.19;
uniform float wash_alpha = 0.13;
uniform float edge_alpha = 0.95;
uniform float bar_alpha = 0.67;
uniform float gap_alpha = 0.056;
// The danger rim: metres wide near the eye, and never under this many pixels far off.
uniform float danger_rim_m = 0.14;
uniform float danger_rim_px = 3.2;
// But of a small mark far off it takes no more than this share of the way to the middle: the red has to stay.
uniform float danger_rim_share = 0.28;
uniform float danger_rim_alpha = 1.0;
// The second rim of a boss's big blow: half its width, and how far it lies inside the outline.
uniform float big_rim_m = 0.16;
uniform float big_rim_in_m = 1.1;
// A danger's bars grow broader far off, so that they never fall under this many pixels.
uniform float danger_bar_px = 5.0;
// Between the red bars of a danger lies the rim's dark, faint where it has still to fill: red is as bright as sand, so
// without colour the bars would be gone there.
uniform float danger_gap_alpha = 0.78;
uniform float danger_wait_alpha = 0.42;

float paint_bars(int kind, vec2 spot, float along, float across, float share, float px) {
	float diag = dot(spot, SLANT) / bar_pitch;
	if (kind == SHOVE) {
		// A body comes down this street: arrowheads along its way.
		diag = (along + abs(across) * 0.9) / bar_pitch;
	}
	if (share > 1.5) {
		diag -= TIME * 0.3;
	}
	float saw = abs(fract(diag) - 0.5) * 2.0;
	float fw = clamp(2.0 * px / bar_pitch, 0.004, 0.5);
	// Flattened to their average where they would be thinner than a few pixels.
	return mix(smoothstep(0.42 - fw, 0.42 + fw, saw), 0.58, smoothstep(0.28, 0.5, fw));
}

// The same bars for a danger. `spot_px` is how far the spot moves over one pixel to the right (xy) and down (zw).
float danger_bars(int kind, vec2 spot, vec4 spot_px, float along, float across, float share, float px) {
	float step_m = kind == SHOVE ? px : max(abs(dot(spot_px.xy, SLANT)), abs(dot(spot_px.zw, SLANT)));
	float level = clamp(log2(max(step_m * danger_bar_px * 2.0 / bar_pitch, 0.001)), 0.0, 3.0);
	float broad = exp2(floor(level));
	float fine = paint_bars(kind, spot / broad, along / broad, across / broad, share, step_m / broad);
	float next = paint_bars(kind, spot / (broad * 2.0), along / (broad * 2.0), across / (broad * 2.0), share, step_m / (broad * 2.0));
	return mix(fine, next, smoothstep(0.7, 1.0, fract(level)));
}

vec2 paint_kind(int kind, vec2 p, vec2 spot, float along, float across, float u, float span,
		float share, float d, float px, float front, float ahead, float edge_m, float flicker, float inset, bool danger,
		vec4 spot_px) {
	float edge_w = max(edge_m, 1.6 * px) + inset;
	float inside = 1.0 - smoothstep(-px, px, d);
	float edge = inside * smoothstep(-edge_w - px, -edge_w + px, d);
	// A thin dark line outside the edge keeps it readable on orange dirt and on pale gravel.
	float rim_w = max(0.07, px);
	float rim = smoothstep(-px, px, d) * (1.0 - smoothstep(rim_w - px, rim_w + px, d)) * 0.55;
	float bar = danger ? danger_bars(kind, spot, spot_px, along, across, share, px) : paint_bars(kind, spot, along, across, share, px);
	float wash = inside * wash_alpha;

	if (kind == LAMPLIT) {
		// Round pools of lamp light down the strip, a shape no other warning has. `span` is its half width.
		float pitch = 2.0 * span;
		float n = floor(along / pitch);
		float out_m = length(vec2(along - (n + 0.5) * pitch, across));
		float pool = 1.0 - smoothstep(span * 0.45, span * 0.95, out_m);
		float beat = TIME * TAU * front + n * 2.1;
		float flick = 1.0 - flicker * (0.14 + 0.09 * sin(beat) + 0.05 * sin(beat * 0.63 + 1.7));
		return vec2(max(edge * edge_alpha, inside * mix(0.1, 0.78, pool) * flick), rim);
	}
	if (kind == DASHED) {
		float dash = step(0.5, fract((abs(across) + along > 0.0 ? along + across : atan(p.y, p.x) * length(p)) / 1.4));
		return vec2(edge * dash, rim * dash);
	}
	if (kind == RING_FRONT) {
		float ring = inside * (1.0 - smoothstep(-px, px, front));
		if (danger) {
			rim = max(rim, ring * (1.0 - bar) * danger_gap_alpha);
			ring *= bar;
		}
		return vec2(max(max(edge * 0.6, wash * 0.5), ring * mix(0.55, edge_alpha, bar)), rim);
	}
	if (kind == SWEEP || kind == HATCH) {
		float spoke = inside * (1.0 - smoothstep(-px, px, front));
		float veil = inside * ahead * mix(gap_alpha, 0.2, bar);
		float line = max(edge * ahead * edge_alpha, spoke * edge_alpha);
		float beside = 0.0;
		if (danger) {
			// The arm's own dark: a line before it, and a thin one inside its rear edge, so none lies where it has passed.
			// `flicker` is its half width. Its pixels are counted across the arm, not across the outline.
			vec2 side = vec2(-p.y, p.x) / max(length(p), 0.01);
			float arm_px = clamp(abs(dot(spot_px.xy, side)) + abs(dot(spot_px.zw, side)), 0.002, 0.6);
			float lead_w = max(danger_rim_m, clamp(0.5 * flicker, 1.6 * arm_px, danger_rim_px * arm_px));
			float rear_w = min(1.6 * arm_px, 0.5 * flicker);
			float lead = smoothstep(-arm_px, arm_px, front) * (1.0 - smoothstep(lead_w - arm_px, lead_w + arm_px, front));
			float rear = smoothstep(-rear_w - arm_px, -rear_w + arm_px, front) * (1.0 - smoothstep(-arm_px, arm_px, front));
			beside = inside * mix(rear, lead, ahead);
			line = max(edge * ahead, inside * (1.0 - smoothstep(-arm_px, arm_px, front))) * edge_alpha;
		}
		if (kind == HATCH) {
			// Lit and dark bars twice as broad as elsewhere: the dangerous side shows without colour.
			float broad = paint_bars(kind, spot * 0.5, 0.0, 0.0, 0.0, px * 0.5);
			veil = inside * ahead * broad * bar_alpha;
			beside = max(beside, inside * ahead * (1.0 - broad) * 0.6 * (1.0 - line));
			return vec2(max(line, veil) * (1.0 - max(beside - 0.6, 0.0) / 0.4), beside);
		}
		return vec2(max(line, veil) * (1.0 - beside), beside);
	}
	// A gathering area starts faint and is brightest as it strikes. A steady rise, no flashes.
	float lit_alpha = bar_alpha;
	float gap_lit = gap_alpha;
	if (kind == GATHER) {
		float heat = clamp(share, 0.0, 1.0);
		heat *= heat;
		lit_alpha = mix(0.4, 0.97, heat);
		gap_lit = mix(gap_alpha, 0.34, heat);
	}
	float filled = 0.0;
	if (share >= 1.0) {
		filled = 1.0;
	} else if (share > 0.0) {
		float soft = px / span;
		filled = 1.0 - smoothstep(share - soft, share + soft, u);
		// The advancing front reads the timing at a glance.
		wash = max(wash, inside * (1.0 - smoothstep(0.12, 0.12 + 2.0 * px, abs(u - share) * span)) * edge_alpha);
	}
	wash = max(wash, inside * filled * mix(gap_lit, lit_alpha, bar));
	if (danger) {
		float gap = (1.0 - bar) * (1.0 - step(0.5, wash));
		wash *= 1.0 - gap;
		rim = max(rim, inside * gap * mix(danger_wait_alpha, danger_gap_alpha, filled) * (1.0 - edge));
	}
	return vec2(max(edge * edge_alpha, wash), rim);
}

float danger_rim(float px, float half_m) {
	return max(danger_rim_m, clamp(danger_rim_share * half_m, 1.6 * px, danger_rim_px * px));
}

// The big blow's second rim: red between two dark lines, a stride inside the first, so that shape alone tells it.
// `left` is 0 where a sweep has passed.
vec2 second_rim(vec2 paint, float d, float px, float half_m, float left) {
	float line_w = max(big_rim_m, 1.6 * px);
	float dark_w = line_w + danger_rim(px, half_m);
	float off = abs(d + min(max(big_rim_in_m, 7.0 * px), 0.42 * half_m));
	float line = left * (1.0 - smoothstep(line_w - px, line_w + px, off));
	float dark = left * (1.0 - smoothstep(dark_w - px, dark_w + px, off)) * (1.0 - line);
	return vec2(max(paint.x * (1.0 - dark), line * edge_alpha), max(paint.y * (1.0 - line), dark));
}

vec2 ground_paint(int kind, vec2 p, vec2 spot, float along, float across, float u, float span,
		float share, float d, float px, float front, float ahead, float edge_m, float flicker, bool danger, vec4 spot_px, float half_m) {
	float rim_w = danger_rim(px, half_m);
	vec2 paint = paint_kind(kind, p, spot, along, across, u, span, share, d, px, front, ahead, edge_m, flicker,
			danger ? rim_w : 0.0, danger, spot_px);
	if (danger) {
		float inside = 1.0 - smoothstep(-px, px, d);
		float rim = inside * smoothstep(-rim_w - px, -rim_w + px, d);
		if (kind == SWEEP || kind == HATCH) {
			// Where the arm has passed nothing is left to fear.
			rim *= max(ahead, 1.0 - smoothstep(-px, px, front));
		}
		paint = vec2(paint.x * (1.0 - rim), max(paint.y * inside, rim * danger_rim_alpha));
	}
	return paint;
}
