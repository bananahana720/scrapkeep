shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/horde_effects.gdshaderinc"

instance uniform vec4 sector; // inner and outer radius, signed turn, seconds to cross
instance uniform vec4 passage; // elapsed seconds, last struck fraction, cooling time, flash limit
instance uniform float quench = 1.0; // 1.0 normal cooling, 0.0 immediately snuffed on break
instance uniform bool debris;
varying vec2 track;
varying float since;
varying flat float weight;
varying flat float taper_length;
varying float offset;
varying vec2 torn; // a chip's own rim: 0 in the middle to 1 at the torn edge, and how hot that side is
varying flat float lit;

const float CHIP_FALL = 16.0;

// A crumb breaks off the floor, hops low, lands and lies there cooling. It stays in the bowl frame while the magnet moves on.
vec3 chip_centre(float id, float angle, float t, out vec3 u, out vec3 v, out float half_size) {
	float seed = fract(id * 0.618034 + 0.17);
	float kick = fract(id * 0.414214 + 0.53);
	vec3 radial = vec3(cos(angle), 0.0, sin(angle));
	vec3 tangent = vec3(-radial.z, 0.0, radial.x) * sign(sector.z);
	float radius = mix(sector.x, sector.y, 0.5 + (seed - 0.5) * (mod(id, 3.0) == 0.0 ? 0.21 : 0.84));
	float rise = 2.0 + 3.0 * kick;
	float land = (rise + sqrt(rise * rise + 0.06 * 4.0 * CHIP_FALL)) / (2.0 * CHIP_FALL);
	float flight = min(t, land);
	vec3 centre = radial * (radius + (seed - 0.5) * 4.0 * flight) - tangent * (1.0 + 3.0 * kick) * flight;
	centre.y = 0.12 + (rise - CHIP_FALL * flight) * flight;
	float yaw = 6.283 * seed + 3.0 * kick * flight;
	// It tumbles in the air and comes to rest flat.
	float tip = (5.0 * seed + (10.0 + 14.0 * kick) * flight) * (1.0 - smoothstep(land - 0.09, land, t));
	u = vec3(cos(yaw), 0.0, sin(yaw));
	v = vec3(-u.z, 0.0, u.x) * cos(tip) + vec3(0.0, 1.0, 0.0) * sin(tip);
	half_size = 0.08 + 0.09 * kick;
	return centre;
}

void vertex() {
	if (VERTEX.y > 1.5) {
		float t = passage.x - sector.w * VERTEX.x;
		weight = -1.0;
		track = UV;
		since = t;
		offset = 0.0;
		taper_length = 0.0;
		// The edge is hottest on the side that tore off last.
		torn = vec2(UV2.y, 0.5 + 0.5 * UV.x);
		lit = 0.0;
		if (debris && VERTEX.x <= passage.y && t >= 0.0 && t < 0.81) {
			vec3 u;
			vec3 v;
			float half_size;
			vec3 centre = chip_centre(VERTEX.z, sector.z * VERTEX.x, t, u, v, half_size);
			vec3 face = u * NORMAL.x + v * NORMAL.y + cross(u, v) * NORMAL.z;
			lit = max(0.0, dot(face, vec3(0.35, 0.84, 0.42)));
			vec3 seen = (MODELVIEW_MATRIX * vec4(centre, 1.0)).xyz;
			vec3 ball = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
			float keep = smoothstep(1.0, 2.0, -seen.z) * horde_coverage(seen, ball);
			// Near the eye a chip still shows no wider than a quarter of the ball.
			if (horde_sight_ball.w > 0.0 && ball.z < 0.0) {
				keep *= min(1.0, 0.25 * horde_sight_ball.w * max(-seen.z, 0.0) / (half_size * -ball.z));
			}
			VERTEX = centre + (u * UV.x + v * UV.y + cross(u, v) * UV2.x) * half_size * keep;
		} else {
			VERTEX = vec3(0.0);
		}
	} else {
		// Collapse fully cooled slices behind the moving spoke.
		float tail = max(0.0, (passage.x - passage.z) / sector.w);
		float fraction = min(max(UV.y, tail), passage.y);
		float angle = sector.z * fraction;
		float pole = VERTEX.y;
		weight = 1.0 - 0.49 * abs(pole);
		taper_length = 0.68 + 0.64 * abs(pole);
		// Leave room for a ragged rim of scale on each side of the hot groove.
		offset = (UV.x * 2.0 - 1.0) * (2.50 * weight + 0.14);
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
	float soot = 1.0 - smoothstep(0.83 + rough, 1.75 + rough, d);
	float groove = 1.0 - smoothstep(0.15, 0.56, abs(d - 0.52 - 0.81 * rough));
	float chip = smoothstep(0.32, 0.70, 0.38 * flake + 0.62 * grit);
	float lip = groove * (0.17 + chip);
	// Draw one broad white-hot pool. Scale closes over its centre first, leaving
	// two raised orange ridges that break up and blacken along the actual arc.
	float weld = (1.0 - smoothstep(0.02, 0.16, since)) * (0.52 + grit);
	float molten = (1.0 - smoothstep(0.06, 0.32 + 0.12 * flake, since)) * (1.0 - smoothstep(0.45, 1.47, d));
	float ember = (1.0 - smoothstep(0.10, 0.48 + 0.14 * flake, since)) * lip;
	// Break up the ends as the weld cools, inside the exact bounds of the sweep.
	float arc = abs(sector.z) * (track.x + (sector.x + sector.y) * 0.5);
	float end = min(track.y, arc - track.y) + (grit - 0.5) * 0.78;
	float taper = smoothstep(0.0, taper_length, end);
	float cool = 1.0 - smoothstep(0.28, 1.0, since / passage.z);
	vec3 iron = vec3(0.016, 0.009, 0.012) + vec3(0.054, 0.035, 0.023) * grit;
	vec3 hot = (vec3(3.6, 1.28, 0.15) * weld + vec3(2.22, 0.52, 0.048) * molten + vec3(3.2, 0.51, 0.035) * ember) * quench;
	float alpha = cool * soot * mix(0.48 + 0.38 * chip, 0.93, weight) * max(taper, min(1.0, weld * quench)) * mix(0.45, 1.0, quench);
	return vec4(iron + hot * passage.w, alpha);
}

void fragment() {
	if (weight < 0.0) {
		// Dark slag with a torn edge that cools from orange-yellow to brown-red.
		vec3 iron = vec3(0.016, 0.012, 0.013) + vec3(0.085, 0.062, 0.050) * lit;
		vec3 glow = mix(vec3(3.6, 1.5, 0.22), vec3(2.0, 0.46, 0.04), smoothstep(0.02, 0.22, since));
		glow = mix(glow, vec3(0.20, 0.038, 0.016), smoothstep(0.20, 0.55, since));
		float edge = smoothstep(0.62, 0.92, torn.x) * mix(0.2, 1.0, smoothstep(0.25, 0.75, torn.y));
		ALBEDO = mix(iron, glow * passage.w, edge * quench);
		ALPHA = (1.0 - smoothstep(0.55, 0.80, since)) * mix(0.25, 1.0, quench);
	} else {
		vec4 streak = score();
		ALBEDO = streak.rgb;
		ALPHA = streak.a;
	}
}
