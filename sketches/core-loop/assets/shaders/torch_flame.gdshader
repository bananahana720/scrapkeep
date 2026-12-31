shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, skip_vertex_transform;

// A cutting flame: a hard white core with standing knots in it, a coloured sheath that shivers and frays outward, and
// where it bites a white pool that throws a low fan of sparks.
uniform vec4 tint : source_color = vec4(1.0);
uniform float light = 1.0;
// 0 holds the flame still, for a player who wants less motion or less flashing.
uniform float alive = 1.0;
const float SHEATH_M = 0.34;
const float BITE_M = 1.25;
varying float along;
varying float across;
varying float share;
varying flat float bite;
varying flat float valve;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

float wave(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash(i), hash(floor(i + 1.5)), f * f * (3.0 - 2.0 * f));
}

void vertex() {
	bite = COLOR.r;
	valve = COLOR.g;
	share = COLOR.b;
	along = UV.x;
	across = UV.y;
	vec3 at = (VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 way = mat3(VIEW_MATRIX) * NORMAL;
	if (bite > 0.5) {
		VERTEX = at + vec3(UV * BITE_M, 0.0) + normalize(-at) * 0.25;
	} else {
		vec3 side = cross(way, at);
		// It leaves the nozzle narrow and opens a little with the way.
		float wide = SHEATH_M * mix(0.55, 1.0, smoothstep(0.0, 5.0, along)) * mix(0.6, 1.0, valve);
		VERTEX = at + side / max(length(side), 0.001) * across * wide;
	}
}

void fragment() {
	vec3 colour;
	float alpha;
	if (bite > 0.5) {
		vec2 p = vec2(along, across);
		float r = length(p);
		float pool = 1.0 - smoothstep(0.08, 0.26 + 0.05 * wave(TIME * alive * 23.0), r);
		float halo = pow(max(0.0, 1.0 - r), 3.0) * 0.5;
		// The fan: single hot grains on their way out, low and flat, each soon replaced by another.
		float turn = atan(p.y + 0.10, abs(p.x)) * 9.0;
		float ray = floor(turn) + (p.x < 0.0 ? 57.0 : 0.0);
		float own = hash(ray + 3.0);
		float clock = TIME * alive * (2.6 + 2.0 * own) + own * 9.0;
		float head = fract(clock) * (0.55 + 0.45 * hash(ray + floor(clock) * 7.0));
		float grain = (1.0 - smoothstep(0.0, 0.10, abs(r - head))) * (1.0 - smoothstep(0.10, 0.42, abs(fract(turn) - 0.5)));
		grain *= alive * step(abs(turn), 6.0) * (1.0 - head) * step(0.2, r);
		float hot = max(pool, grain);
		colour = mix(tint.rgb * 1.3, grain > pool ? vec3(2.6, 2.1, 1.3) : vec3(2.7), hot);
		alpha = max(hot, halo);
	} else {
		float shiver = wave(along * 2.3 - TIME * alive * 38.0) * 0.6 + wave(along * 6.1 - TIME * alive * 71.0) * 0.4;
		float off = abs(across + (wave(along * 1.1 - TIME * alive * 17.0) - 0.5) * 0.18 * smoothstep(0.5, 4.0, along));
		// Knots stand in the core near the nozzle and wash out further along.
		float knot = pow(0.5 + 0.5 * cos(along * 9.0), 3.0) * exp(-along * 0.35);
		float core = 1.0 - smoothstep(0.08 + 0.07 * knot, 0.20 + 0.10 * knot, off);
		float edge = 0.62 + 0.38 * shiver;
		float sheath = pow(clamp(1.0 - off / edge, 0.0, 1.0), 1.4);
		colour = mix(tint.rgb * (1.0 + 0.6 * shiver), vec3(2.7), core * (0.75 + 0.25 * knot));
		alpha = max(core * 0.95, sheath * 0.72);
		// The short flame of an unopened valve licks to a point.
		alpha *= valve > 0.9 ? 1.0 : (1.0 - smoothstep(0.2, 1.0, share + 0.35 * off)) * 0.85;
	}
	ALBEDO = colour;
	ALPHA = alpha * light * smoothstep(0.9, 2.6, -VERTEX.z);
}
