shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform vec4 sector; // inner and outer radius, signed turn, seconds to cross
instance uniform vec4 passage; // elapsed seconds, last struck fraction, cooling time, flash limit
varying vec2 track;
varying float since;

void vertex() {
	// Grow the strip only behind the moving spoke. Every point keeps its own time of contact.
	float fraction = min(UV.y, passage.y);
	float angle = sector.z * fraction;
	float radius = mix(sector.x, sector.y, UV.x);
	VERTEX = vec3(cos(angle) * radius, 0.0, sin(angle) * radius);
	track = vec2(radius - (sector.x + sector.y) * 0.5, abs(angle) * radius);
	since = max(0.0, passage.x - sector.w * fraction);
}

float speck(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.113, 0.109, 0.137));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(speck(i), speck(i + vec2(1, 0)), f.x),
		mix(speck(i + vec2(0, 1)), speck(i + vec2(1)), f.x), f.y);
}

void fragment() {
	// The central pole tears a wide furrow. Its two neighbours leave broken, parallel scores.
	float pitch = (sector.y - sector.x) * 0.25;
	float pole = clamp(round(track.x / pitch), -1.0, 1.0);
	float weight = 1.0 - 0.60 * abs(pole);
	float x = track.x - pole * pitch;
	// The widest soot edge is 1.25 + 0.75, with at most 0.14 m of sideways jitter.
	if (since >= passage.z || abs(x) > 2.0 * weight + 0.14) {
		discard;
	}
	float flake = grain(track * vec2(3.9, 1.65));
	float grit = grain(track * vec2(18.0, 5.0));
	float rough = 0.52 * flake + 0.23 * grit;
	float d = abs(x + 0.28 * (grit - 0.5)) / weight;
	float soot = 1.0 - smoothstep(0.46 + rough, 1.25 + rough, d);
	float groove = 1.0 - smoothstep(0.12, 0.43, abs(d - 0.3 - 0.6 * rough));
	float chip = smoothstep(0.32, 0.70, 0.38 * flake + 0.62 * grit);
	float lip = groove * (0.17 + chip);
	float weld = (1.0 - smoothstep(0.0, 0.14, since)) * (0.54 + grit);
	float ember = (1.0 - smoothstep(0.06, 0.58 + 0.26 * flake, since)) * lip;
	// Break up the ends as the weld cools, inside the exact bounds of the sweep.
	float arc = abs(sector.z) * (track.x + (sector.x + sector.y) * 0.5);
	float end = min(track.y, arc - track.y) + (grit - 0.5) * 0.78;
	float taper = smoothstep(0.0, 0.68 + 0.64 * abs(pole), end);
	float cool = 1.0 - smoothstep(0.51, 1.0, since / passage.z);
	vec3 iron = vec3(0.016, 0.009, 0.012) + vec3(0.054, 0.035, 0.023) * grit;
	vec3 hot = vec3(3.6, 1.05, 0.13) * weld + vec3(2.0, 0.31, 0.028) * ember;
	ALBEDO = iron + hot * passage.w;
	ALPHA = cool * soot * mix(0.48 + 0.38 * chip, 0.93, weight) * max(taper, min(1.0, weld));
}
