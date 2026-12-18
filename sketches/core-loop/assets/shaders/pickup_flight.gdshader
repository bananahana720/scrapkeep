shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Each entry holds a world-space offset from the ball and the elapsed seconds.
uniform vec4 flights[5];
uniform vec2 fans[5]; // Horizontal and vertical spread from the wreck.
uniform float delays[5]; // Offset a second stream between catches in the first.
uniform vec4 timing; // Throw, return, launch interval and catch interval.
uniform vec3 catch_fx; // Glint time, trailing time and ball radius.
uniform vec4 finish; // Metal opacity, scale, trail opacity and highlight strength.

varying flat vec4 piece;

vec2 turn(vec2 p, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec3 flight_point(float t, float hang, vec3 start, vec3 arc, vec3 end) {
	float rise = min(t / hang, 1.0);
	float pull = clamp((t - hang) / timing.y, 0.0, 1.0);
	vec3 crest = start + arc * (rise * (2.0 - rise));
	// Bend out over each shoulder, then turn smartly toward the rim.
	// Metal, glint and both ends of the ribbon share this camera-space path.
	float bow = 4.0 * pull * (1.0 - pull);
	crest.xy += vec2(arc.x * 0.14, 0.52 - 0.22 * abs(arc.x)) * bow;
	return mix(crest, end, pull * (0.32 + 0.68 * pull));
}

#include "res://assets/shaders/horde_effects.gdshaderinc"
varying vec3 particle_view;

void vertex() {
	float kind = INSTANCE_CUSTOM.x;
	vec4 flight = flights[int(INSTANCE_CUSTOM.y)];
	float rank = INSTANCE_CUSTOM.z;
	float side = INSTANCE_CUSTOM.w;
	float cog = mod(rank, 2.0);
	float age = max(0.0, flight.w - rank * timing.z);
	float hang = timing.x + rank * (timing.w - timing.z) + delays[int(INSTANCE_CUSTOM.y)];
	float landed = age - hang - timing.y;
	mat3 facing = mat3(MODEL_MATRIX);
	// The batch follows the shown centre even when there are no enemies.
	horde_ball_view = (VIEW_MATRIX * MODEL_MATRIX[3]).xyz;
	// Catch metal, ribbon and glint on the upper shoulders. Leave the pilot's
	// eyes and the hook sight clear even as the camera pitches.
	vec2 shoulder = vec2(side < 0.0 ? -1.0 : 1.0, 1.0 - 0.45 * abs(side));
	vec3 end = vec3(normalize(shoulder) * 1.54, 0.08) * catch_fx.z;
	vec3 pos;
	if (kind == 3.0) {
		float u = clamp(landed / catch_fx.x, 0.0, 1.0);
		vec2 glint = turn(VERTEX.xy, side * 0.4) * (1.18 + 0.68 * u) * finish.y;
		pos = facing * (end + vec3(glint, 0.14));
		piece = vec4(kind, cog, u, finish.z);
	} else {
		vec3 start = transpose(facing) * flight.xyz;
		vec2 fan = fans[int(INSTANCE_CUSTOM.y)];
		float spread = abs(side);
		// Alternate high and low crests. The spread varies by wreck so
		// successive handfuls don't stack at the top.
		float outboard = sign(side) * (1.85 + 4.95 * spread) * fan.x;
		float lift = 2.65 + 0.55 * cog + 1.35 * sin(11.0 * spread + 0.25 * rank + 0.65);
		vec3 arc = vec3(outboard - start.x * 0.65, lift * fan.y, (spread - 0.5) * 2.2);
		float pull = clamp((age - hang) / timing.y, 0.0, 1.0);
		float tip = min(age, hang + timing.y);
		vec3 at = facing * flight_point(tip, hang, start, arc, end);
		float depth = -(horde_ball_view + mat3(VIEW_MATRIX) * at).z;
		float size = smoothstep(0.5, 5.0, depth);
		if (kind == 2.0) {
			float tail = max(0.0, age - catch_fx.y);
			vec3 past = facing * flight_point(tail, hang, start, arc, end);
			vec3 across = cross(at - past, facing[2]);
			float span = dot(across, across);
			across *= inversesqrt(max(0.002, span));
			// Fit the tapered strip through the midpoint of the same curling path.
			vec3 mid = facing * flight_point((tip + tail) * 0.5, hang, start, arc, end);
			float bend = dot(mid - (at + past) * 0.5, across);
			float width = (0.145 + 0.26 * pull) * finish.y * size;
			pos = mix(at, past, UV.y) + across * (1.0 - UV.y) * (VERTEX.x * width + 4.0 * UV.y * bend);
			float fade = (0.78 + 0.22 * pull) * (1.0 - smoothstep(0.0, catch_fx.x, landed));
			piece = vec4(kind, cog, 0.0, finish.z * fade * step(0.002, span));
		} else {
			float spin = side * 4.7 + rank * 2.4 + age * (4.6 + cog * 2.0);
			vec3 stamp = VERTEX;
			stamp.xy = turn(stamp.xy, spin);
			stamp.yz = turn(stamp.yz, 0.30 * cos(spin));
			stamp.xz = turn(stamp.xz, -0.76 * sin(spin * 1.65));
			float radius = (0.42 + cog * 0.075) * finish.y * smoothstep(0.0, 0.10, age) * (1.0 - 0.62 * pow(pull, 6.0));
			pos = at + facing * stamp * radius * size;
			piece = vec4(kind, sin(spin * 2.0), finish.w, finish.x);
		}
	}
	particle_view = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + pos, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(particle_view, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float token = piece.x;
	float cog = token < 1.5 ? token : piece.y;
	vec3 ink = vec3(0.021, 0.025, 0.037);
	vec3 bronze = vec3(0.43, 0.073, 0.003);
	vec3 shade = mix(vec3(0.008, 0.29, 0.18), bronze, cog);
	vec3 enamel = mix(vec3(0.02, 1.06, 0.53), vec3(1.80, 0.63, 0.01), cog);
	vec3 shine = mix(vec3(1.58, 2.65, 2.15), vec3(3.45, 2.34, 0.61), cog);
	vec3 col;
	float alpha = piece.w;
	if (token < 1.5) {
		float level = max(UV2.x, 0.0);
		col = mix(ink, shade * 1.15, smoothstep(0.05, 0.22, level));
		col = mix(col, enamel * 1.28, smoothstep(0.22, 0.58, level));
		col = mix(col, shine * 1.35, smoothstep(0.70, 1.0, level));
		float sweep = abs(dot(p, vec2(0.80, -0.43)) - piece.y);
		float gleam = 1.0 - smoothstep(0.03, 0.26, sweep);
		col += shine * (1.25 * gleam * level * piece.z);
		if (cog < 0.5 && UV2.y > 0.13) {
			float cuts = abs(abs(p.y - p.x * 0.28) - 0.14);
			float notch = (1.0 - smoothstep(0.055, 0.085, cuts)) * (1.0 - smoothstep(0.40, 0.45, abs(p.x)));
			col = mix(col, ink, notch);
			col = mix(col, shine, 1.0 - smoothstep(0.055, 0.095, length(abs(p) - vec2(0.58, 0.28))));
		}
	} else if (token < 2.5) {
		float head = 1.0 - UV.y;
		float d = abs(p.x);
		float core = 1.0 - smoothstep(0.0, 0.56, d);
		col = mix(enamel * 1.45, shine * 2.65, core * (0.55 + 0.45 * head));
		alpha *= pow(head, 1.05) * (1.0 - smoothstep(0.45, 1.0, d));
	} else {
		vec2 q = abs(p);
		float d = min(q.x + 3.4 * q.y, 1.04 * q.y + 3.1 * q.x);
		float r = length(q);
		float star = 1.0 - smoothstep(0.68, 0.96, d);
		float catch_ring = 1.0 - smoothstep(0.03, 0.11, abs(r - 0.30 - piece.z * 0.48));
		float core = 1.0 - smoothstep(0.20, 0.46, r);
		col = mix(enamel * 1.15, shine * 2.1, max(core, star) * finish.w);
		alpha *= max(max(core, star), catch_ring * 0.95) * (1.0 - smoothstep(0.38, 1.0, piece.z));
	}
	ALBEDO = col;
	float lens = smoothstep(1.35, 4.2, -particle_view.z);
	ALPHA = alpha * lens * rim_coverage(particle_view, horde_ball_view, catch_fx.z * 1.10);
}
