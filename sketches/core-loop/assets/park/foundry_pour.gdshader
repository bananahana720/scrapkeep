shader_type spatial;
render_mode cull_disabled, unshaded;
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Pahoehoe slag run down the brick bank (refs: pahoehoe-lava-01, lava-channel-02).
// Dark folded charcoal crust plates drift and tear downhill; incandescent heat stays
// inside the cracks, advancing front, and lower lip; a ragged upper edge licks up the
// bricks and cools to a dull cherry-red afterglow. No blur, no cell+1.0 hashes.
uniform float rim;
// Metres below the rim the ragged upper edge bites, least and most.
uniform vec2 jag_top;
// The lit front's run down the bank, and how far it wanders either way.
uniform float front_mps;
uniform float front_jag;
uniform float seconds;
uniform float open_heat;
// What is left of the fire in the cracks once the crust has set, 1 to 0. It burns nobody.
uniform float ember;
// How much of the set iron has crumbled away, plate by plate, 0 to 1.
uniform float crumbled;
uniform float brightness;
// Dry ground: centre in the bowl, then radius.
uniform vec3 dry;
varying vec2 bowl;

vec2 next_cell(vec2 c, vec2 d) {
	return floor(c + d + 0.5);
}

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec2 hash22(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

float noise2(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(cell);
	float b = hash21(next_cell(cell, vec2(1.0, 0.0)));
	float c = hash21(next_cell(cell, vec2(0.0, 1.0)));
	float d = hash21(next_cell(cell, vec2(1.0, 1.0)));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm3(vec2 p) {
	return 0.58 * noise2(p) + 0.28 * noise2(p * 2.13 + vec2(7.1, 3.4)) + 0.14 * noise2(p * 4.31 - vec2(2.7, 5.9));
}

// Voronoi plate distance: x = edge crack distance (F2 - F1), y = plate ID hash.
vec2 plates(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	float id = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 cell = next_cell(n, g);
			vec2 o = hash22(cell);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < f1) {
				f2 = f1;
				f1 = d;
				id = hash21(cell + vec2(17.3, 9.1));
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return vec2(sqrt(f2) - sqrt(f1), id);
}

void vertex() {
	bowl = VERTEX.xz;
}

void fragment() {
	if (!IN_SHADOW_PASS && (VERTEX.z > -0.45 || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) { discard; }
	if (length(bowl - dry.xy) < dry.z) { discard; }
	float radius = max(1.0, length(bowl));
	float ang = atan(bowl.y, bowl.x);
	float arc_m = ang * radius;
	float drop = rim - radius; // 0 at top rim, ~16 at bank foot
	float span = 16.0;
	float flow_v = drop - seconds * 2.35;

	// Ragged upper edge that licks up the bricks while preserving exact arc ends.
	float tongue_n = fbm3(vec2(arc_m * 0.42, seconds * 0.35 + 1.9));
	float tongue_hi = noise2(vec2(arc_m * 1.45, seconds * 0.9 - 3.1));
	float upper_bite = mix(jag_top.x, jag_top.y, (1.95 * tongue_n + 0.85 * tongue_hi) / 2.8);
	if (!IN_SHADOW_PASS && drop < upper_bite) { discard; }

	// Advancing front racing downslope on pour start.
	float warp = fbm3(vec2(arc_m * 0.34, flow_v * 0.30)) - 0.5;
	float head = seconds * front_mps - drop + warp * 2.0 * front_jag;
	float pool = smoothstep(-0.9, 0.45, head);
	float front = 1.0 - smoothstep(0.0, 0.95, abs(head));

	// Two scales of rigid drifting charcoal crust plates (NO radial smearing, NO blur).
	vec2 flow_uv = vec2(arc_m * 0.46 + warp * 1.15, flow_v * 0.42);
	vec2 p_big = plates(flow_uv);
	vec2 p_sub = plates(flow_uv * 2.15 + vec2(p_big.y * 5.2, 2.7));

	// Crisp tearing crack width widens when hot/fresh, pinches shut as it cools.
	float tear = 0.045 + open_heat * 0.075 + (1.0 - smoothstep(0.2, 4.5, seconds)) * 0.035;
	float crack_big = 1.0 - smoothstep(tear * 0.28, tear, p_big.x + (tongue_hi - 0.5) * 0.025);
	float crack_sub = (1.0 - smoothstep(0.015, 0.042 + open_heat * 0.035, p_sub.x)) * 0.72;
	float crack = max(crack_big, crack_sub);

	// Folded pahoehoe rope wrinkles across each rigid plate surface.
	float rope_phase = flow_v * 4.6 + p_big.y * 12.0 + sin(arc_m * 1.8 + p_big.y * 6.0) * 0.85;
	float rope = 0.5 + 0.5 * sin(rope_phase);
	float rope_sharp = smoothstep(0.20, 0.88, rope);

	// Brightest molten zones: plate cracks, advancing front, lower pooling lip, small upper rim licks.
	float lower_lip = (1.0 - smoothstep(0.0, 2.35, (span - drop) + warp * 1.8)) * (0.65 + 0.35 * tongue_hi);
	float upper_lick = (1.0 - smoothstep(0.0, 1.35, drop - upper_bite)) * smoothstep(0.32, 0.82, tongue_hi);
	float flame_lick = upper_lick * (0.55 + 0.45 * noise2(vec2(arc_m * 2.8, seconds * 4.2 + drop * 1.5)));

	float hot_zone = max(max(crack, lower_lip * 0.92), max(front, flame_lick * 0.88));
	float core_temp = clamp(hot_zone * pool * smoothstep(0.06, 0.95, open_heat), 0.0, 1.0);
	float incandescent = clamp(max(front, lower_lip * 0.75 + crack_big * 0.58) * pool * open_heat, 0.0, 1.0);

	// Dark charcoal-silver pahoehoe crust (high value contrast against glowing cracks).
	float plate_val = mix(0.028, 0.125, p_big.y * 0.55 + rope_sharp * 0.45);
	// Set iron has no fire to draw its shape, so it shows folds, grain and deep cracks of its own, not flat plates.
	float set = 1.0 - smoothstep(0.0, 0.3, open_heat);
	float grain = fbm3(vec2(arc_m, flow_v) * 3.4);
	if (crumbled > 0.0 && smoothstep(0.1, 0.9, mix(grain, p_big.y, 0.4)) <= crumbled) { discard; }
	float split = p_big.x + (grain - 0.5) * 0.12;
	float groove = 1.0 - smoothstep(0.03, 0.17, split);
	float cold = (0.022 + 0.05 * rope_sharp + 0.02 * p_big.y) * (0.45 + 1.1 * grain) * (1.0 - 0.85 * groove);
	plate_val = mix(plate_val, cold, set);
	vec3 crust = vec3(plate_val * 0.96, plate_val * 0.94, plate_val * 1.02);
	crust += vec3(0.36, 0.040, 0.004) * ember * set * pool * (1.0 - smoothstep(0.0, 0.075, split)) * (0.35 + 0.65 * tongue_hi);

	// Cooling bricks/cracks glow dull cherry-red while the rigid crust plates stay dark charcoal!
	float afterglow = smoothstep(0.02, 0.35, open_heat) * (1.0 - smoothstep(0.45, 0.95, open_heat));
	vec3 dull_red = vec3(0.52, 0.045, 0.006) * afterglow * (0.12 + 0.88 * max(crack, lower_lip * 0.65));

	// Molten colour ramp: deep crimson -> bright furnace orange -> hot gold-cream core.
	vec3 magma = mix(vec3(0.68, 0.055, 0.005), vec3(1.52, 0.46, 0.020), smoothstep(0.18, 0.72, core_temp));
	magma = mix(magma, vec3(2.15, 1.48, 0.62), smoothstep(0.62, 0.98, incandescent));

	// Hot orange-red rim bounce inside the immediate edge of each crust plate.
	float rim_heat = (1.0 - smoothstep(tear, tear * 2.4, p_big.x)) * pool * open_heat;
	vec3 edge_glow = vec3(0.55, 0.09, 0.01) * rim_heat * 0.65;

	// While it burns, the plates between the cracks glow too. Black iron is always safe.
	vec3 skin = vec3(0.62, 0.085, 0.004) * open_heat * pool * (0.40 + 0.35 * p_big.y);

	ALBEDO = crust * (1.0 - core_temp * 0.55) + edge_glow + dull_red + brightness * (magma * core_temp + skin * (1.0 - core_temp));
}
