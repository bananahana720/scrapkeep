shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Each entry holds a world-space offset from the ball and the elapsed seconds.
uniform vec4 flights[5];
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
	arc.xz = turn(arc.xz, -1.30 * pull);
	vec3 crest = start + arc * (rise * (2.0 - rise));
	return mix(crest, end, pull * pull * (0.5 + 0.5 * pull));
}

#include "res://assets/shaders/horde_effects.gdshaderinc"
varying vec3 particle_view;
varying flat vec3 catch_view;

void vertex() {
	float kind = INSTANCE_CUSTOM.x;
	vec4 flight = flights[int(INSTANCE_CUSTOM.y)];
	float rank = INSTANCE_CUSTOM.z;
	float angle = INSTANCE_CUSTOM.w;
	float cog = mod(rank, 2.0);
	float age = max(0.0, flight.w - rank * timing.z);
	float hang = timing.x + rank * (timing.w - timing.z);
	float landed = age - hang - timing.y;
	mat3 facing = mat3(MODEL_MATRIX);
	catch_view = MODELVIEW_MATRIX[3].xyz;
	float side = cos(angle);
	// Land the metal, ribbon and glint together on the upper rim, above the
	// pilot's eyes even as the camera pitches and the ball rolls.
	vec3 end = facing * normalize(vec3(side * 0.86, 1.0, 0.39)) * catch_fx.z;
	if (horde_clear_effects) {
		// Catch the gear at the outside edge, keeping the glint beside the pilot.
		end = facing * vec3(normalize(vec2(side, 0.82)) * 1.32, 0.12) * catch_fx.z;
	}
	vec3 pos;
	if (kind == 3.0) {
		float u = clamp(landed / catch_fx.x, 0.0, 1.0);
		vec2 glint = turn(VERTEX.xy, side * 0.4) * (1.34 - u * 0.62) * finish.y;
		pos = end + facing * vec3(glint, 0.13);
		piece = vec4(kind, cog, u, finish.z);
	} else {
		vec3 arc = vec3(side * (3.0 + 0.18 * rank), 2.65 + 1.05 * sin(angle * 2.3 + 0.9), sin(angle) * 2.2);
		float pull = clamp((age - hang) / timing.y, 0.0, 1.0);
		float tip = min(age, hang + timing.y);
		vec3 at = flight_point(tip, hang, flight.xyz, arc, end);
		float depth = -(catch_view + mat3(VIEW_MATRIX) * at).z;
		float size = smoothstep(0.5, 5.0, depth);
		if (kind == 2.0) {
			float tail = max(0.0, age - catch_fx.y);
			vec3 past = flight_point(tail, hang, flight.xyz, arc, end);
			vec3 across = cross(at - past, facing[2]);
			float span = dot(across, across);
			across *= inversesqrt(max(0.002, span));
			// Fit the tapered strip through the midpoint of the same curling path.
			vec3 mid = flight_point((tip + tail) * 0.5, hang, flight.xyz, arc, end);
			float bend = dot(mid - (at + past) * 0.5, across);
			float width = (0.095 + 0.17 * pull) * finish.y * size;
			pos = mix(at, past, UV.y) + across * (1.0 - UV.y) * (VERTEX.x * width + 4.0 * UV.y * bend);
			float fade = (0.52 + 0.48 * pull) * (1.0 - smoothstep(0.0, catch_fx.x, landed));
			piece = vec4(kind, cog, 0.0, finish.z * fade * step(0.002, span));
		} else {
			float spin = angle + age * (4.6 + cog * 2.0);
			vec3 stamp = VERTEX;
			stamp.xy = turn(stamp.xy, spin);
			stamp.yz = turn(stamp.yz, 0.30 * cos(spin));
			stamp.xz = turn(stamp.xz, -0.76 * sin(spin * 1.65));
			float radius = (0.42 + cog * 0.075) * finish.y * smoothstep(0.0, 0.10, age) * (1.0 - 0.62 * pow(pull, 6.0));
			pos = at + facing * stamp * radius * size;
			piece = vec4(kind, sin(spin * 2.0), finish.w, finish.x);
		}
	}
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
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
		col = mix(ink, shade, smoothstep(0.10, 0.28, level));
		col = mix(col, enamel, smoothstep(0.28, 0.66, level));
		col = mix(col, shine, smoothstep(0.78, 1.0, level));
		float sweep = abs(dot(p, vec2(0.80, -0.43)) - piece.y);
		float gleam = 1.0 - smoothstep(0.04, 0.22, sweep);
		col += shine * (0.55 * gleam * level * piece.z);
		if (cog < 0.5 && UV2.y > 0.13) {
			float cuts = abs(abs(p.y - p.x * 0.28) - 0.14);
			float notch = (1.0 - smoothstep(0.055, 0.085, cuts)) * (1.0 - smoothstep(0.40, 0.45, abs(p.x)));
			col = mix(col, ink, notch);
			col = mix(col, shine, 1.0 - smoothstep(0.055, 0.095, length(abs(p) - vec2(0.58, 0.28))));
		}
	} else if (token < 2.5) {
		float head = 1.0 - UV.y;
		float d = abs(p.x);
		col = mix(enamel, shine, 1.0 - smoothstep(0.0, 0.40, d));
		alpha *= head * (1.0 - smoothstep(0.5, 1.0, d));
	} else {
		vec2 q = abs(p);
		float star = 1.0 - smoothstep(0.0, 0.95, sqrt(q.x) + sqrt(q.y));
		float glow = 1.0 - smoothstep(0.09, 0.60, length(q));
		col = mix(enamel, shine * 1.7, min(1.0, star * 4.0));
		alpha *= min(1.0, star * 3.7 + glow * 0.48) * (1.0 - piece.z);
	}
	ALBEDO = col;
	vec3 across = catch_view - particle_view * (dot(catch_view, particle_view) / max(0.0001, dot(particle_view, particle_view)));
	float rim = smoothstep(0.83, 1.22, dot(across, across) / (catch_fx.z * catch_fx.z));
	float lens = smoothstep(1.35, 4.2, -particle_view.z);
	ALPHA = alpha * lens * rim * horde_coverage(particle_view, horde_ball_view);
}
