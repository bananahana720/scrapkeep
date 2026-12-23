shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://src/world/trough_bow.gdshaderinc"

// Round the ball and the eye behind it the water stays this shallow, so the rider looks over it and never through it.
const float NEAR_DEEP_M = 0.9;
const float NEAR_M = 9.0;
const float NEAR_OUT_M = 24.0;
const float WASH_UNDER_M = 0.95;

// VERTEX is the floor point, NORMAL the way across, UV [metres along, -1 to 1 across], UV2.x how far up the outside wall
// of the bend the fast water leans. The crest climbs to there, and a thin tongue runs ahead of it where the push is strongest.
// The depth curve is TroughRide.depth_behind; tests/trough_ride_test.gd holds the two together.
uniform float front_m = -10000.0;
uniform float body_m = 300.0;
uniform float crest_deep_m = 4.6;
uniform float body_deep_m = 2.6;
uniform float radius_m = 7.0;
uniform float flat_m = 2.0;
uniform float wide_half_m = 0.0;
uniform float wide_until_m = 0.0;
// Between these two there is no floor: the water breaks up and falls white.
uniform vec2 gap_m = vec2(-1.0, -1.0);
// Between these two the trough has come down, and there is no water.
uniform vec2 gone_m = vec2(0.0);
// The floor bends while the bridge breaks, and the water lies on it.
uniform vec2 bow = vec2(0.0);
uniform vec3 deep : source_color = vec3(0.10, 0.31, 0.35);
uniform vec3 bright : source_color = vec3(0.33, 0.62, 0.61);
uniform vec3 foam : source_color = vec3(0.86, 0.95, 0.92);

const float FILM_HALF_M = 3.2;
const float FILM_M = 0.22;
uniform float tongue_m = 14.0;

varying float back_m;
varying vec2 flow;
varying float loose;
varying float clear;

float grain(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float eddy(vec2 p) {
	vec2 base = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(base), grain(base + vec2(1.0, 0.0)), f.x), mix(grain(base + vec2(0.0, 1.0)), grain(base + vec2(1.0)), f.x), f.y);
}

float depth_behind(float back) {
	if (back <= 0.0 || back >= body_m) {
		return 0.0;
	}
	float crest = crest_deep_m * smoothstep(0.0, 5.0, back);
	return mix(crest, body_deep_m, smoothstep(5.0, 26.0, back)) * (1.0 - smoothstep(body_m - 40.0, body_m, back));
}

void vertex() {
	back_m = front_m - UV.x;
	vec3 side = NORMAL;
	float deep_m = depth_behind(back_m);
	float held = sqrt(max(radius_m * radius_m - pow(radius_m - min(deep_m, radius_m), 2.0), 0.0)) + flat_m * 0.5;
	float wide = 1.0 - smoothstep(wide_until_m - 12.0, wide_until_m, UV.x);
	float film = (1.0 - smoothstep(0.0, 3.0, back_m)) * (1.0 - wide);
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 sight = CAMERA_POSITION_WORLD - horde_sight_ball.xyz;
	float share = clamp(dot(at - horde_sight_ball.xyz, sight) / max(dot(sight, sight), 0.01), 0.0, 1.0);
	float open = step(0.001, horde_sight_ball.w) * (1.0 - smoothstep(NEAR_M, NEAR_OUT_M, distance(at, horde_sight_ball.xyz + sight * share)));
	clear = open;
	float half_m = max(max(held, wide_half_m * wide), FILM_HALF_M * film * smoothstep(-tongue_m, -tongue_m * 0.4, back_m));
	float chop = sin(UV.x * 0.9 + TIME * 7.0 + UV.y * 3.0) * 0.18 + sin(UV.x * 0.37 - TIME * 5.0 - UV.y * 5.0) * 0.22;
	// The head tumbles: its crest is never one straight line.
	float tumble = smoothstep(-1.0, 4.0, back_m) * (1.0 - smoothstep(10.0, 24.0, back_m));
	chop += (eddy(vec2(UV.x * 0.55 - TIME * 5.0, UV.y * 3.0 + TIME * 1.3)) - 0.5) * 2.2 * tumble;
	half_m += (eddy(vec2(UV.x * 0.45 - TIME * 4.0, sign(UV.y) * 7.0)) - 0.5) * 1.4 * step(0.4, deep_m);
	float edge = 1.0 - UV.y * UV.y * 0.35;
	float across = UV.y * half_m;
	float bowl = radius_m - sqrt(max(radius_m * radius_m - across * across, 0.0));
	float level = deep_m * edge + chop * step(0.4, deep_m) - 0.12;
	// Where it runs wide it has no wall to climb, and washes round the lower half of the ball: higher up it would be cut
	// away from in front of the eye, and the ground under it would look dry.
	float over_ball = max(horde_sight_ball.y - at.y - WASH_UNDER_M, 0.3);
	level = mix(level, min(level, mix(bowl + NEAR_DEEP_M, over_ball, wide) + chop * 0.3), open);
	float up = max(level, (bowl + FILM_M) * film);
	float lean = UV2.x * (1.0 - wide) * mix(1.0, 0.2, smoothstep(8.0, 40.0, back_m));
	vec2 off = vec2(across, up - radius_m);
	off = vec2(off.x * cos(lean) - off.y * sin(lean), off.x * sin(lean) + off.y * cos(lean));
	VERTEX.y += bow_up(UV.x, bow) * (1.0 - smoothstep(bow_span.y, bow_span.y + 4.0, UV.x));
	VERTEX += side * (off.x + sin(lean) * flat_m * 0.5) + vec3(0.0, off.y + radius_m, 0.0);
	NORMAL = normalize(vec3(-cos(UV.x * 0.9 + TIME * 7.0) * 0.18, 1.0, -cos(UV.x * 0.37 - TIME * 5.0) * 0.14));
	loose = smoothstep(gap_m.x - 2.0, gap_m.x + 3.0, UV.x) * (1.0 - smoothstep(gap_m.y, gap_m.y + 6.0, UV.x));
	flow = vec2(UV.x - TIME * 24.0, UV.y * half_m);
}

void fragment() {
	if (UV.x > gone_m.x && UV.x < gone_m.y) {
		discard;
	}
	// Torn along its front, so the head arrives in tongues and not as an edge.
	float torn = back_m + (eddy(vec2(flow.y * 0.8, TIME * 2.5)) - 0.5) * 5.0;
	if (torn < -tongue_m || back_m > body_m || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec2 run = vec2(flow.x * 0.34, flow.y * 1.35);
	run.y += eddy(run * 0.7) * 1.1;
	float cells = eddy(run) * 0.6 + eddy(run * vec2(2.6, 2.3) + 17.0) * 0.4;
	float head = (1.0 - smoothstep(3.0, 20.0, torn)) * mix(1.0, 0.45, clear);
	float wall = smoothstep(0.80, 1.0, abs(UV.y) + (cells - 0.5) * 0.3) * step(0.0, back_m);
	float white = smoothstep(0.66 - head * 0.36, 0.74 - head * 0.30, cells + wall * 0.35 + loose * 0.3);
	float shine = smoothstep(0.40, 0.52, cells);
	ALBEDO = mix(mix(deep, bright, shine * 0.75), foam, white);
	ROUGHNESS = mix(0.15, 0.6, white);
	EMISSION = foam * white * 0.10;
	// Ahead of the head only its foam runs, in lace. In the gap it falls in threads.
	float lace = smoothstep(0.42, 0.58, cells + smoothstep(-tongue_m, 0.0, torn) * 0.4);
	float solid = mix(lace * 0.9, mix(0.86, 0.97, white), smoothstep(-1.5, 1.0, torn));
	float threads = sin(flow.y * 3.7 + sin(flow.x * 0.4)) * 0.5 + 0.5 + sin(flow.x * 1.1) * 0.25;
	// Its edge on the wall frays: the sheet never ends in a straight line.
	solid *= smoothstep(1.0, 0.86, abs(UV.y) + (cells - 0.5) * 0.24);
	ALPHA = solid * mix(1.0, smoothstep(0.35, 0.75, threads), loose);
}
