shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform vec4 sector; // inner and outer radius, signed turn, seconds to cross
instance uniform vec4 passage; // elapsed seconds, last struck fraction, cooling time, flash limit
instance uniform bool debris;
varying vec2 track;
varying float since;
varying flat float weight;
varying flat float taper_length;
varying float offset;

// Chip centres stay in the bowl frame. The magnet moves on while they tumble back down.
vec3 throw_chip(float id, float angle, float t, vec2 corner) {
	float seed = fract(id * 0.618034 + 0.17);
	float kick = fract(id * 0.414214 + 0.53);
	vec3 radial = vec3(cos(angle), 0.0, sin(angle));
	vec3 tangent = vec3(-radial.z, 0.0, radial.x) * sign(sector.z);
	float radius = mix(sector.x, sector.y, 0.08 + 0.84 * seed);
	vec3 centre = radial * (radius + (seed - 0.5) * 3.0 * t) - tangent * (2.0 + 4.0 * kick) * t;
	centre.y = 0.12 + (5.8 + 5.2 * kick - 14.0 * t) * t;
	float spin = 5.0 * seed + (10.0 + 14.0 * kick) * t;
	vec2 edge = mat2(vec2(cos(spin), sin(spin)), vec2(-sin(spin), cos(spin))) * corner;
	return centre + (radial * edge.x + vec3(0.0, 1.0, 0.0) * edge.y + tangent * (0.47 * edge.x)) * (0.30 + 0.45 * kick);
}

void vertex() {
	if (VERTEX.y > 1.5) {
		float t = passage.x - sector.w * VERTEX.x;
		weight = -1.0;
		track = UV;
		since = t;
		offset = 0.0;
		taper_length = 0.0;
		bool struck = debris && VERTEX.x <= passage.y && t >= 0.0 && t < 0.81;
		VERTEX = struck ? throw_chip(VERTEX.z, sector.z * VERTEX.x, t, UV) : vec3(0.0);
	} else {
		// Collapse fully cooled slices behind the moving spoke.
		float tail = max(0.0, (passage.x - passage.z) / sector.w);
		float fraction = min(max(UV.y, tail), passage.y);
		float angle = sector.z * fraction;
		float pole = VERTEX.y;
		weight = 1.0 - 0.60 * abs(pole);
		taper_length = 0.68 + 0.64 * abs(pole);
		// Bound each score by its widest soot edge (1.25 + 0.75) plus 0.14 m of jitter.
		offset = (UV.x * 2.0 - 1.0) * (2.0 * weight + 0.14);
		float radius = (sector.x + sector.y) * 0.5 + (sector.y - sector.x) * 0.25 * pole + offset;
		VERTEX = vec3(cos(angle) * radius, 0.0, sin(angle) * radius);
		track = vec2(radius - (sector.x + sector.y) * 0.5, abs(angle) * radius);
		since = max(0.0, passage.x - sector.w * fraction);
	}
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

vec4 score() {
	float flake = grain(track * vec2(3.9, 1.65));
	float grit = grain(track * vec2(18.0, 5.0));
	float rough = 0.52 * flake + 0.23 * grit;
	float d = abs(offset + 0.28 * (grit - 0.5)) / weight;
	float soot = 1.0 - smoothstep(0.46 + rough, 1.25 + rough, d);
	float groove = 1.0 - smoothstep(0.12, 0.43, abs(d - 0.3 - 0.6 * rough));
	float chip = smoothstep(0.32, 0.70, 0.38 * flake + 0.62 * grit);
	float lip = groove * (0.17 + chip);
	float weld = (1.0 - smoothstep(0.0, 0.14, since)) * (0.54 + grit);
	float ember = (1.0 - smoothstep(0.06, 0.58 + 0.26 * flake, since)) * lip;
	// Break up the ends as the weld cools, inside the exact bounds of the sweep.
	float arc = abs(sector.z) * (track.x + (sector.x + sector.y) * 0.5);
	float end = min(track.y, arc - track.y) + (grit - 0.5) * 0.78;
	float taper = smoothstep(0.0, taper_length, end);
	float cool = 1.0 - smoothstep(0.51, 1.0, since / passage.z);
	vec3 iron = vec3(0.016, 0.009, 0.012) + vec3(0.054, 0.035, 0.023) * grit;
	vec3 hot = vec3(3.6, 1.05, 0.13) * weld + vec3(2.0, 0.31, 0.028) * ember;
	float alpha = cool * soot * mix(0.48 + 0.38 * chip, 0.93, weight) * max(taper, min(1.0, weld));
	return vec4(iron + hot * passage.w, alpha);
}

void fragment() {
	if (weight < 0.0) {
		float heat = (1.0 - smoothstep(0.02, 0.47, since)) * passage.w;
		float edge = smoothstep(0.08, 0.20, track.x + 0.45 * track.y);
		ALBEDO = vec3(0.045, 0.021, 0.012) + heat * mix(vec3(1.5, 0.23, 0.02), vec3(4.2, 1.9, 0.39), edge);
		ALPHA = 1.0 - smoothstep(0.45, 0.79, since);
	} else {
		vec4 streak = score();
		ALBEDO = streak.rgb;
		ALPHA = streak.a;
	}
}
