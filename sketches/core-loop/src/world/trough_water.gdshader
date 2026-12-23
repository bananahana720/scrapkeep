shader_type spatial;
render_mode cull_disabled, depth_draw_always;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://src/world/trough_bow.gdshaderinc"
#define WATER_SEES
#include "res://assets/shaders/water_body.gdshaderinc"
#include "res://assets/shaders/water_surge.gdshaderinc"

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
const float FILM_HALF_M = 3.2;
const float FILM_M = 0.22;
// It begins in threads where it runs in over an edge that has just lost its span.
const float FRAYS_M = 7.0;
uniform float tongue_m = 14.0;
// Metres a second the ball runs faster than the water. Below 0 the water overtakes it and the V points ahead.
uniform float slip_mps = 0.0;

// The current, and the crest that outruns it and falls over itself.
const float FLOW_MPS = 24.0;
const float HEAD_MPS = 31.0;
const float OVERHANG_M = 3.4;
// Waves that stand where they are while the water runs through them.
const float STANDING_M = 11.0;
const float STANDING_HIGH_M = 0.24;
// How high the long and the short lumps of its head are, against the waves behind it.
const float HEAP = 1.5;
const float LUMP = 1.3;
// At its front it rolls over itself: a lip of foam, this long, whose lumps stand this high.
const float LIP_LONG_M = 5.0;
const float LIP_HIGH_M = 0.9;

varying float back_m;
varying vec2 at_m;
varying float loose;
varying float clear;
varying float deep_at;
varying float half_at;
varying float rough_head;
varying float up_share;
varying vec3 way_along;
varying vec3 way_side;
varying vec3 way_up;

float depth_behind(float back) {
	if (back <= 0.0 || back >= body_m) {
		return 0.0;
	}
	float crest = crest_deep_m * smoothstep(0.0, 5.0, back);
	return mix(crest, body_deep_m, smoothstep(5.0, 26.0, back)) * (1.0 - smoothstep(body_m - 40.0, body_m, back));
}

void vertex() {
	// Its front is never one line across: tongues of it shoot ahead and fall back.
	float tongue = (textureLod(water_waves, vec2(UV.y * 0.31, TIME * 0.045), 2.0).b - 0.5) * 11.0;
	back_m = front_m - UV.x + tongue * (1.0 - smoothstep(10.0, 40.0, abs(front_m - UV.x)));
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
	float body = smoothstep(0.3, 1.2, deep_m);
	// The head falls over itself: lumps of every size run forward over its crest.
	rough_head = smoothstep(-1.0, 4.0, back_m) * (1.0 - smoothstep(9.0, 34.0, back_m));
	vec2 run = vec2(UV.x - TIME * FLOW_MPS, UV.y * half_m);
	vec2 over = vec2(UV.x - TIME * HEAD_MPS, UV.y * half_m);
	float chop = water_lift(run * vec2(0.8, 1.0), 5.0, 3.0) + water_standing(vec2(UV.x, run.y), STANDING_M, STANDING_HIGH_M).x;
	chop += (water_lift(over, 5.0, 3.0) * HEAP + water_lift(over.yx + 3.0, 2.2, 2.0) * LUMP) * rough_head;
	float rolls = smoothstep(-0.5, 1.2, back_m) * (1.0 - smoothstep(LIP_LONG_M * 0.5, LIP_LONG_M * 1.6, back_m));
	chop += (surge_lumps(back_m, UV.y * half_m, TIME, 4.5) - 0.3) * LIP_HIGH_M * rolls;
	half_m += (textureLod(water_waves, vec2(run.x * 0.045, sign(UV.y) * 0.31), 3.0).b - 0.5) * 2.2 * body;
	float edge = 1.0 - UV.y * UV.y * 0.35;
	float across = UV.y * half_m;
	float bowl = radius_m - sqrt(max(radius_m * radius_m - across * across, 0.0));
	float level = deep_m * edge + chop * body - 0.12;
	// Where it runs wide it has no wall to climb, and washes round the lower half of the ball: higher up it would be cut
	// away from in front of the eye, and the ground under it would look dry.
	float over_ball = max(horde_sight_ball.y - at.y - WASH_UNDER_M, 0.3);
	level = mix(level, min(level, mix(bowl + NEAR_DEEP_M, over_ball, wide) + chop * 0.3), open);
	float up = max(level, (bowl + FILM_M) * film);
	float lean = UV2.x * (1.0 - wide) * mix(1.0, 0.2, smoothstep(8.0, 40.0, back_m));
	vec2 off = vec2(across, up - radius_m);
	off = vec2(off.x * cos(lean) - off.y * sin(lean), off.x * sin(lean) + off.y * cos(lean));
	VERTEX.y += bow_up(UV.x, bow) * (1.0 - smoothstep(bow_span.y, bow_span.y + 4.0, UV.x));
	// The crest outruns its own foot and hangs over it.
	vec3 ahead = cross(vec3(0.0, 1.0, 0.0), side);
	VERTEX += ahead * OVERHANG_M * smoothstep(0.35, 1.0, up / crest_deep_m) * (1.0 - smoothstep(4.0, 11.0, back_m)) * (1.0 - open);
	VERTEX += side * (off.x + sin(lean) * flat_m * 0.5) + vec3(0.0, off.y + radius_m, 0.0);
	way_along = normalize(mat3(VIEW_MATRIX) * ahead);
	way_side = normalize(mat3(VIEW_MATRIX) * (side * cos(lean) + vec3(0.0, sin(lean), 0.0)));
	way_up = normalize(mat3(VIEW_MATRIX) * (vec3(0.0, cos(lean), 0.0) - side * sin(lean)));
	NORMAL = vec3(0.0, 1.0, 0.0);
	loose = smoothstep(gap_m.x - 2.0, gap_m.x + 3.0, UV.x) * (1.0 - smoothstep(gap_m.y, gap_m.y + 6.0, UV.x));
	loose = max(loose, step(gone_m.x + 0.1, gone_m.y) * (1.0 - smoothstep(gone_m.y, gone_m.y + FRAYS_M, UV.x)));
	at_m = vec2(UV.x, across);
	deep_at = deep_m;
	up_share = up / crest_deep_m;
	half_at = half_m;
}

void fragment() {
	if (UV.x > gone_m.x && UV.x < gone_m.y) {
		discard;
	}
	// Torn along its front, so the head arrives in tongues and not as an edge.
	float ragged = texture(water_foam, vec2(at_m.y / 9.0, TIME * 0.21)).r - 0.5;
	float torn = back_m + ragged * 5.0;
	float shown = chase_coverage(VERTEX, VIEW_MATRIX);
	if (torn < -tongue_m || back_m > body_m || shown <= 0.0) {
		discard;
	}
	float body = smoothstep(0.3, 1.2, deep_at);
	float to_edge = half_at - abs(at_m.y);
	vec2 run = at_m - vec2(TIME * FLOW_MPS, 0.0);
	vec2 over = at_m - vec2(TIME * HEAD_MPS, 0.0);

	// Slopes of what the vertices drew: the swell, the waves that stand, the head's lumps, the crown of the stream.
	vec3 swell = water_wave(run * vec2(0.8, 1.0), 5.0);
	vec2 stands = water_standing(at_m, STANDING_M, STANDING_HIGH_M);
	vec3 heap = water_wave(over, 5.0);
	vec3 lump = water_wave(over.yx + 3.0, 2.2);
	vec2 lumps = heap.xy * HEAP + lump.yx * LUMP;
	// Metres over the middle of the waves here: the troughs are dark, the tops thin and lighter, and the foam sits on them.
	float high_m = swell.z + stands.x * body + (heap.z * HEAP + lump.z * LUMP) * rough_head * 0.6;
	float top = smoothstep(0.08, 0.62, high_m);

	// White on the tops, coarse and thick at the head and sparse behind it, and torn where the water beats on the boards.
	float drift = texture(water_waves, run / vec2(71.0, 23.0)).b;
	float head = 1.0 - smoothstep(4.0, 40.0, torn);
	// Behind the head it runs dark and open, with foam drawn out into long strings along the current. Round blots of
	// foam would read as dry earth wherever the sun does not reach.
	float strings = texture(water_foam, run / vec2(90.0, 9.0)).r * 0.6 + texture(water_foam, run / vec2(38.0, 4.0) + 0.37).b * 0.4;
	float cover = max(0.14 * smoothstep(0.42, 0.70, drift) + 0.30 * top, 0.66 * smoothstep(0.46, 0.86, strings));
	cover += 0.75 * (1.0 - smoothstep(0.10, 0.9, to_edge + (drift - 0.5) * 1.4));
	// The head is dark and wet inside. Its white is what tears off along the top.
	float rim = smoothstep(0.72, 1.02, up_share + ragged * 0.35) * smoothstep(-2.0, 1.0, back_m) * (1.0 - smoothstep(7.0, 16.0, back_m)) * (1.0 - clear);
	cover = mix(cover, 0.20 + 0.42 * top, head) + 0.55 * rim + loose * 0.4;
	// Its front stands over the boards like a wall, and under the lip there is no light and no foam.
	float under = (1.0 - smoothstep(0.45, 1.0, up_share + ragged * 0.3)) * smoothstep(-1.0, 0.5, back_m) * (1.0 - smoothstep(4.0, 11.0, back_m)) * (1.0 - clear);
	cover *= 1.0 - 0.85 * under;
	float lumps_here = surge_lumps(back_m, at_m.y, TIME, 3.0);
	float lip = smoothstep(-2.0, 0.0, torn) * (1.0 - smoothstep(LIP_LONG_M * 0.35, LIP_LONG_M, torn + (lumps_here - 0.5) * 2.0));
	cover = max(cover, lip * (0.62 + 0.36 * lumps_here));

	vec3 ball = VERTEX - (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	float way = slip_mps < 0.0 ? -1.0 : 1.0;
	float strength = step(0.001, horde_sight_ball.w) * body * smoothstep(0.5, 9.0, abs(slip_mps));
	vec3 wake = water_wake(vec2(dot(ball, way_along) * way, dot(ball, way_side)), 5.0 + abs(slip_mps), strength, 0.0, texture(water_foam, run / vec2(7.0, 4.0) + 0.21).r - 0.5);
	cover += wake.x * 0.75;

	WaterRun w = water_run(at_m, TIME * FLOW_MPS, 3.4);
	w.lean = (swell.xy + vec2(stands.y, 0.0) + lumps * rough_head * 0.7) * body;
	w.lean.y -= 0.7 * at_m.y / max(half_at * half_at, 1.0) * deep_at;
	w.lean += wake.yz * vec2(way, 1.0);
	// Along the boards it climbs a finger's breadth, and that wet rim catches the sky.
	w.lean.y += sign(at_m.y) * 0.8 * (1.0 - smoothstep(0.05, 0.6, to_edge)) * body;
	// Between the foam it is smooth, so at a flat angle the sky lies in it, also in the shade.
	w.chop = mix(0.38, 1.0, head);
	w.cover = cover * mix(1.0, 0.75, clear * (1.0 - head) * (1.0 - min(wake.x, 1.0)));
	w.stirred = 1.0;
	w.crest = smoothstep(-0.30, 0.50, high_m) * (1.0 - under);
	w.coarse = 1.0 - smoothstep(8.0, 34.0, torn);
	w.airy = 0.55;
	w.gloss = 1.0;
	w.swallows = 2.6;
	WaterFace f = water_face(w, mat3(way_along, way_side, way_up), VERTEX, VIEW, SCREEN_UV, FRAGCOORD.xy, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	ALBEDO = f.albedo * mix(1.0, mix(0.60, 1.10, lumps_here), lip);
	EMISSION = f.emission;
	NORMAL = f.normal;
	RADIANCE = f.mirror;
	ROUGHNESS = f.rough;
	SPECULAR = f.specular;
	BACKLIGHT = f.back;

	// Ahead of the head only its foam runs, in lace. In the gap it falls in threads.
	float thin = water_white(f.web, smoothstep(-tongue_m, 0.0, torn) * 0.75, 0.2);
	float fray = smoothstep(0.0, 0.35, to_edge + (f.web - 0.5) * mix(0.9, 3.0, head) - 0.8 * head);
	float threads = water_white(f.web, 0.62, 0.2);
	ALPHA = mix(thin * 0.92, 1.0, smoothstep(-1.5, 1.0, torn)) * fray * mix(1.0, threads, max(loose, rim * 0.85)) * shown * water_near(VERTEX);
}
