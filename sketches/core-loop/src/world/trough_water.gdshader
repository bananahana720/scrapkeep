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
// of the bend the fast water leans, and the crest climbs to there.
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
// Metres the ball is behind the front, below 0 while the flood has yet to reach it.
uniform float ball_back_m = -1000.0;

// The current, and the crest that outruns it and falls over itself.
const float FLOW_MPS = 24.0;
// Its head is a breaker: a steep face, and a lip of foam that is thrown ahead over it and falls. The lip starts to lean out
// this far behind the front, is out furthest at the second, and is water again at the third. How far it is thrown changes
// across the trough, and it never gets past the front itself.
const vec3 LIP_AT_M = vec3(1.6, 3.9, 9.5);
const vec2 THROWN_M = vec2(1.8, 3.5);
// Waves that stand where they are while the water runs through them, and ridges drawn out along it.
const float STANDING_M = 11.0;
const float STANDING_HIGH_M = 0.13;
// Its foam is torn by this much to either side of where it hurts. The sheet itself starts straight: a ragged one would fold
// the lip from one column of it to the next.
const float RAGGED_M = 0.27;
// Thin water runs this far up the boards over its edge.
const float CLIMBS_M = 0.9;
const vec3 HEAD_SILT = vec3(0.052, 0.066, 0.042);
// Behind its crest it is dark and greener than wood or sand, also in full sun: that and the sky in it say that it is wet.
// Where the crest has just beaten air into it, it is a little lighter.
const vec3 RUNS = vec3(0.024, 0.036, 0.024);
const vec3 AIRED = vec3(0.070, 0.094, 0.066);
// Its patches of foam are larger than a river's.
const float FOAM_SIZE = 0.55;
// The breaker as the ball sees it come: deep brown-green water, and foam only where it breaks, brown with silt where it
// is thin.
const vec3 BREAKER = vec3(0.066, 0.064, 0.034);
const vec3 GOLD_FOAM = vec3(0.36, 0.32, 0.23);
// Daylight that comes through a hand's breadth of silty water.
const vec3 SHINES = vec3(0.40, 0.30, 0.10);
// The water climbs its face this fast and goes over the lip.
const float CLIMB_MPS = 5.0;
// Tongues of foam run over the boards this far ahead of it.
const float RUNS_AHEAD_M = 4.5;
// They run until its front is this far past the ball, where nobody sees its edge any more.
const vec2 EDGE_UNTIL_M = vec2(12.0, 26.0);
// Foam is white where the light falls on it, takes the colour of the sky in the shade, and has brown water in its holes.
const vec3 FROTH = vec3(0.83, 0.85, 0.83);
// The sun over the canyon is so warm that white foam turns cream under it. Foam that lies in it is this much cooler.
const vec3 COOLS = vec3(0.70, 0.88, 1.22);
// At a flat angle this water mirrors the sky and the sun more than still water would, as its small waves turn to them.
const float SKY = 1.25;
// Its closed foam is gone this far behind the crest, and the strings that are left are this full.
const float TEARS_M = 4.0;
const float STRINGS = 0.55;

varying float back_m;
varying vec2 at_m;
varying float loose;
varying float clear;
varying float deep_at;
varying float half_at;
// 0 at the foot of its face, 1 where its crest is highest.
varying float up_share;
// Metres along its surface that its face and its lip add to the metres along the trough. A pattern laid out in them does not
// smear where the water stands upright.
varying float extra_m;
// Metres the water stands over the boards here, below 0 where it only runs up them.
varying float over_wall;
// True metres along its surface from the front, and from the tip of its lip: below 0 on its face, above it on its back.
varying float along_m;
varying float off_tip;
// Metres along the trough until the water reaches this spot of the boards, below 0 where it stands.
varying float ahead_m;
varying float is_wide;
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

float thrown(float back, float reach) {
	return reach * smoothstep(LIP_AT_M.x, LIP_AT_M.y, back) * (1.0 - smoothstep(LIP_AT_M.y, LIP_AT_M.z, back));
}

// Metres along the surface from the front to this far behind it.
float surface_m(float back, float reach) {
	float step_m = clamp(back, 0.0, LIP_AT_M.z) / 12.0;
	float sum = back - step_m * 12.0;
	for (int i = 0; i < 12; i++) {
		float from = step_m * float(i);
		sum += length(vec2(step_m - thrown(from + step_m, reach) + thrown(from, reach), depth_behind(from + step_m) - depth_behind(from)));
	}
	return sum;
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
	// What lies beyond the ball, seen from the eye, hides nothing: a flood that still has to come stands at its full height.
	float beyond = dot(at - horde_sight_ball.xyz, sight) / max(length(sight), 0.1);
	open *= max(smoothstep(-5.0, -1.0, beyond), smoothstep(-2.0, 2.0, ball_back_m));
	clear = open;
	float half_m = max(max(held, wide_half_m * wide), FILM_HALF_M * film * smoothstep(-tongue_m, -tongue_m * 0.4, back_m));
	float body = smoothstep(0.3, 1.2, deep_m);
	vec2 run = vec2(UV.x - TIME * FLOW_MPS, UV.y * half_m);
	// Behind the head it is smooth, with long low ridges along the current.
	float chop = water_lift(run * vec2(0.22, 1.1), 2.4, 3.0) + water_standing(vec2(UV.x, run.y), STANDING_M, STANDING_HIGH_M).x;
	float rolls = smoothstep(1.2, 3.4, back_m) * (1.0 - smoothstep(6.0, 16.0, back_m));
	chop += (surge_lumps(back_m, UV.y * half_m, TIME, 4.5) - 0.4) * 0.9 * rolls;
	half_m += (textureLod(water_waves, vec2(run.x * 0.045, sign(UV.y) * 0.31), 3.0).b - 0.5) * 0.8 * body;
	float edge = 1.0 - UV.y * UV.y * 0.35;
	float across = UV.y * half_m;
	// The sheet also covers the boards that it is about to reach. The water itself keeps its shape.
	float next_m = depth_behind(clamp(back_m + RUNS_AHEAD_M, 0.0, LIP_AT_M.z));
	float next_half = sqrt(max(radius_m * radius_m - pow(radius_m - min(next_m, radius_m), 2.0), 0.0)) + flat_m * 0.5;
	next_half *= (1.0 - wide) * (1.0 - smoothstep(EDGE_UNTIL_M.x, EDGE_UNTIL_M.y, ball_back_m)) * step(back_m, LIP_AT_M.z);
	if (next_half > half_m) {
		across = UV.y * next_half;
		float share_of = min(abs(across) / max(half_m, 0.1), 1.0);
		edge = 1.0 - share_of * share_of * 0.35;
		half_m = next_half;
	}
	float bowl = radius_m - sqrt(max(radius_m * radius_m - across * across, 0.0));
	float level = deep_m * edge + chop * body - 0.12;
	// Where it runs wide it has no wall to climb, and washes round the lower half of the ball: higher up it would be cut
	// away from in front of the eye, and the ground under it would look dry.
	float over_ball = max(horde_sight_ball.y - at.y - WASH_UNDER_M, 0.3);
	level = mix(level, min(level, mix(bowl + NEAR_DEEP_M, over_ball, wide) + chop * 0.3), open);
	// The boards themselves, with the level strip in their middle. Over its edge a film of water runs up them.
	float boards = radius_m - sqrt(max(radius_m * radius_m - pow(max(abs(across) - flat_m * 0.5, 0.0), 2.0), 0.0));
	over_wall = mix(level - boards, deep_m, wide);
	is_wide = wide;
	float up = max(level, (bowl + FILM_M) * film);
	float lies_m = mix(0.05, FILM_M, step(0.01, next_half) * (1.0 - smoothstep(4.0, LIP_AT_M.z, back_m)));
	up = max(up, (boards + lies_m) * max(body, step(0.01, next_half)) * (1.0 - wide));
	// Solve depth_behind for the height of the boards here: so far behind the front the water gets to this spot.
	float wants = (boards + 0.12) / (crest_deep_m * edge);
	ahead_m = 5.0 * (0.5 - sin(asin(1.0 - 2.0 * clamp(wants, 0.0, 1.0)) / 3.0)) - back_m + 12.0 * max(wants - 1.0, 0.0);
	// Behind its crest it falls again, round the ball it lies low, and there it stands only where it is over the boards.
	ahead_m = max(ahead_m, mix(-100.0, (boards - level) * 3.0, max(smoothstep(3.0, 5.0, back_m), open)));
	float lean = UV2.x * (1.0 - wide) * mix(1.0, 0.2, smoothstep(8.0, 40.0, back_m));
	vec2 off = vec2(across, up - radius_m);
	off = vec2(off.x * cos(lean) - off.y * sin(lean), off.x * sin(lean) + off.y * cos(lean));
	VERTEX.y += bow_up(UV.x, bow) * (1.0 - smoothstep(bow_span.y, bow_span.y + 4.0, UV.x));
	vec3 ahead = cross(vec3(0.0, 1.0, 0.0), side);
	float ragged = smoothstep(0.25, 0.75, textureLod(water_waves, vec2(across / 31.0, TIME * 0.11), 3.0).b);
	float reach = mix(THROWN_M.x, THROWN_M.y, ragged) * (1.0 - open) * edge;
	float out_m = thrown(back_m, reach);
	VERTEX += ahead * out_m;
	// The same all across, or the pattern would kink from one column of the sheet to the next.
	float mean_reach = (THROWN_M.x + THROWN_M.y) * 0.5 * (1.0 - open);
	float mean_out = thrown(back_m, mean_reach);
	extra_m = deep_m + (back_m < LIP_AT_M.y ? mean_out : 2.0 * mean_reach - mean_out);
	along_m = back_m;
	off_tip = 100.0;
	if (back_m < 40.0) {
		along_m = surface_m(back_m, mean_reach);
		off_tip = along_m - surface_m(LIP_AT_M.y, mean_reach);
	}
	vec2 placed = vec2(off.x + sin(lean) * flat_m * 0.5, off.y + radius_m);
	// Leaned over, the sheet would dip under the level strip of the floor. It stays on the boards.
	float curls_m = max(abs(placed.x) - flat_m * 0.5, 0.0);
	if (next_half > 0.01 && curls_m < radius_m * 0.85) {
		placed.y = max(placed.y, radius_m - sqrt(radius_m * radius_m - curls_m * curls_m) + 0.08);
	}
	VERTEX += side * placed.x + vec3(0.0, placed.y, 0.0);
	// The way down its surface, from its back over the lip and down its face.
	vec3 lifts = vec3(0.0, cos(lean), 0.0) - side * sin(lean);
	float steps = 1.0 - (thrown(back_m + 0.3, reach) - thrown(back_m - 0.3, reach)) / 0.6;
	float climbs = (depth_behind(back_m + 0.3) - depth_behind(back_m - 0.3)) / 0.6 * edge * (1.0 - open);
	way_along = normalize(mat3(VIEW_MATRIX) * (ahead * steps - lifts * climbs));
	way_side = normalize(mat3(VIEW_MATRIX) * (side * cos(lean) + vec3(0.0, sin(lean), 0.0)));
	way_up = normalize(mat3(VIEW_MATRIX) * (ahead * climbs + lifts * steps));
	NORMAL = vec3(0.0, 1.0, 0.0);
	loose = smoothstep(gap_m.x - 2.0, gap_m.x + 3.0, UV.x) * (1.0 - smoothstep(gap_m.y, gap_m.y + 6.0, UV.x));
	loose = max(loose, step(gone_m.x + 0.1, gone_m.y) * (1.0 - smoothstep(gone_m.y, gone_m.y + FRAYS_M, UV.x)));
	at_m = vec2(UV.x, across);
	deep_at = deep_m;
	up_share = back_m > 5.0 ? 1.0 : deep_m / crest_deep_m;
	half_at = half_m;
}

// Smooth noise, 0 to 1. Drawn out along the current it makes strands that swell, taper and end softly.
float strands(vec2 at) {
	return clamp((textureLod(water_waves, at, 2.0).b - 0.5) * 2.6 + 0.5, 0.0, 1.0);
}

// Strings of foam, a hand to a foot wide and many metres long, in bundles: 1 in the middle of one.
float strung(vec2 at) {
	float string = texture(water_waves, at / vec2(61.0, 2.3), 1.0).b * 0.6 + texture(water_waves, at / vec2(37.0, 1.1) + 0.4, 1.0).b * 0.4;
	float bundle = texture(water_waves, at / vec2(97.0, 11.0) + 0.2, 1.0).b;
	return smoothstep(0.58, 0.70, string * 0.6 + bundle * 0.4);
}

float head_lumps(vec2 at) {
	return smoothstep(0.36, 0.64, textureLod(water_waves, vec2((at.x + TIME * 5.0) / 23.0, at.y / 17.0), 2.0).b * 0.6
			+ textureLod(water_waves, vec2((at.x + TIME * 7.0) / 9.0, at.y / 7.0) + 0.3, 2.0).b * 0.4);
}

void fragment() {
	if (UV.x > gone_m.x && UV.x < gone_m.y) {
		discard;
	}
	float ragged = texture(water_foam, vec2(at_m.y / 5.0, TIME * 0.21)).r - 0.5;
	float torn = back_m + ragged * 2.0 * RAGGED_M;
	float shown = chase_coverage(VERTEX, VIEW_MATRIX);
	if (torn < -tongue_m || back_m > body_m || shown <= 0.0) {
		discard;
	}
	float body = smoothstep(0.3, 1.2, deep_at);
	// Metres to where it meets the boards. On open ground, to its side.
	float to_edge = mix(over_wall * 1.6, half_at - abs(at_m.y), is_wide);
	vec2 at = vec2(at_m.x - extra_m, at_m.y);
	vec2 run = at - vec2(TIME * FLOW_MPS, 0.0);

	// Slopes of what the vertices drew: the ridges along it and the waves that stand.
	vec3 ridges = water_wave(run * vec2(0.22, 1.1), 2.4);
	vec2 stands = water_standing(at_m, STANDING_M, STANDING_HIGH_M);
	float drift = texture(water_waves, run / vec2(71.0, 23.0)).b;

	// Right behind the crest the foam is almost closed. Within a few metres it tears open, and what is left is drawn out into
	// long thin strings along the current, with dark water between.
	float wake_m = max(back_m - LIP_AT_M.y, 0.0);
	float patches = texture(water_foam, run / vec2(23.0, 11.0) + 0.37).r * 0.6 + texture(water_foam, run / vec2(6.1, 4.7) + 0.11).b * 0.4;
	float fine = texture(water_foam, run / vec2(6.4, 3.1) + 0.71).g;
	float strings = strung(run);
	float nets = mix(0.80, 0.0, smoothstep(0.5, TEARS_M, wake_m)) + (patches - 0.5) * 1.6 * smoothstep(0.0, 2.0, wake_m) * (1.0 - smoothstep(TEARS_M - 1.0, TEARS_M + 5.0, wake_m));
	float cover = max(clamp(nets, 0.0, 1.0), strings * STRINGS * mix(1.0, 0.76, smoothstep(10.0, 60.0, wake_m)) * smoothstep(2.0, 8.0, wake_m));
	// It gathers along the boards.
	cover = max(cover, 0.75 * (1.0 - smoothstep(0.1, 0.8, to_edge + (patches - 0.5) * 2.0)) * body);
	cover += (fine - 0.5) * 0.25 * smoothstep(0.02, 0.3, cover);

	// The breaker: its lip is one bright roll. Under it the water stands dark, smooth and steep, with threads of foam that
	// fall down its face, and it beats white on the boards at its foot.
	float face = (1.0 - smoothstep(LIP_AT_M.y - 1.0, LIP_AT_M.y - 0.2, back_m)) * (1.0 - clear);
	float threads = texture(water_foam, vec2(at.x + TIME * 7.0, at.y) / vec2(15.0, 4.3) + 0.13).r * 0.6 + texture(water_foam, vec2(at.x + TIME * 9.0, at.y) / vec2(6.0, 2.6)).r * 0.4;
	float hangs = smoothstep(0.62, 0.74, up_share + (threads - 0.5) * 0.8);
	float beats = 1.0 - smoothstep(0.5, 1.1, back_m + (threads - 0.5) * 1.6);
	cover = mix(cover, max(0.95 * smoothstep(0.54, 0.70, threads), max(hangs, beats)), face);
	float lip = smoothstep(LIP_AT_M.x, LIP_AT_M.y, back_m) * (1.0 - smoothstep(LIP_AT_M.y + 0.4, LIP_AT_M.y + 3.4, back_m + (patches - 0.5) * 7.0)) * (1.0 - clear);
	cover = max(cover, lip * (1.0 - face));
	float under = face * (1.0 - max(hangs, beats));
	// The head is a body of brown-green water. Where it is thin, right under the lip, light comes through it.
	float head = smoothstep(0.0, 1.0, back_m) * (1.0 - smoothstep(9.0, 30.0, back_m)) * body;
	float thin = max(face * smoothstep(0.35, 0.72, up_share), lip * (1.0 - face));
	float roll = max(face * max(hangs, beats), lip * (1.0 - face));
	cover += loose * 0.4;

	vec3 ball = VERTEX - (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	float way = slip_mps < 0.0 ? -1.0 : 1.0;
	float strength = step(0.001, horde_sight_ball.w) * body * smoothstep(0.5, 9.0, abs(slip_mps));
	vec3 wake = water_wake(vec2(dot(ball, way_along) * way, dot(ball, way_side)), 5.0 + abs(slip_mps), strength, 0.0, texture(water_foam, run / vec2(7.0, 4.0) + 0.21).r - 0.5);
	cover += wake.x * 0.75;

	WaterRun w = water_run(at * FOAM_SIZE, TIME * FLOW_MPS * FOAM_SIZE, 1.8);
	w.pixel /= FOAM_SIZE;
	w.lean = (ridges.xy * vec2(0.22, 1.1) + vec2(stands.y, 0.0)) * body;
	w.lean.y -= 0.7 * at_m.y / max(half_at * half_at, 1.0) * deep_at;
	// Lumps of foam roll over in the lip and at its foot: light on their tops, dark in between.
	vec2 rolling = vec2(mix(back_m + extra_m, along_m, step(ball_back_m, 0.0)), at_m.y);
	float lumps = head_lumps(rolling);
	vec3 up = way_up;
	if (roll > 0.01) {
		vec2 tips = vec2(lumps - head_lumps(rolling + vec2(0.3, 0.0)), head_lumps(rolling + vec2(0.0, 0.3)) - lumps) / 0.3 * 1.1 * roll;
		up = normalize(way_up - way_along * tips.x - way_side * tips.y);
	}
	w.lean += wake.yz * vec2(way, 1.0);
	// Along the boards it climbs a finger's breadth, and that wet rim catches the sky.
	w.lean.y += sign(at_m.y) * 0.8 * (1.0 - smoothstep(0.05, 0.6, to_edge)) * body;
	// Between the foam it is smooth, so at a flat angle the sky lies in it, also in the shade.
	w.chop = mix(0.30, 0.6, roll);
	w.cover = cover * mix(1.0, 0.75, clear * (1.0 - min(wake.x, 1.0)));
	float beaten = head * (1.0 - face) * (1.0 - smoothstep(1.0, 9.0, wake_m + (patches - 0.5) * 8.0));
	w.silt = mix(mix(RUNS * (1.0 + clamp(ridges.z, -0.5, 0.8)), HEAD_SILT * (1.0 + 1.1 * thin), head), AIRED, 0.8 * beaten);
	w.coarse = 0.7 * roll;
	w.airy = mix(0.55, 0.9, max(roll, face));
	w.gloss = 1.0;
	// Until it reaches the ball the breaker is drawn on its own: past the ball it is the water he rides.
	float comes = (1.0 - clear) * (1.0 - smoothstep(-2.0, 3.0, ball_back_m)) * (1.0 - smoothstep(16.0, 32.0, back_m + (drift - 0.5) * 12.0)) * (1.0 - is_wide);
	float breaks = 0.0;
	float froth = 0.0;
	// Down the back of the breaker the strings of the current take over from the fibres.
	float back = smoothstep(1.5, 5.0, off_tip);
	vec2 hollows = vec2(0.0);
	if (comes > 0.003) {
		// Fibres of foam that the current draws up the face and over the lip, in bundles with dark water between.
		vec2 flow = vec2(along_m - TIME * CLIMB_MPS, at_m.y);
		float fibre = strands(flow / vec2(58.0, 1.9)) * 0.6 + strands(flow / vec2(33.0, 0.9) + 0.4) * 0.4;
		float bundle = strands(flow / vec2(83.0, 9.0) + 0.2);
		float grain = texture(water_foam, flow / vec2(9.0, 3.4)).r - 0.5;
		float drawn_out = 0.85 * smoothstep(0.74, 0.97, fibre * 0.5 + bundle * 0.5 - 0.10 * smoothstep(0.0, 2.0, off_tip));
		// The lip foams. Strands hang from it down its face, others trail back over its shoulder, each as long as it likes.
		float hang_m = 0.7 + 2.4 * fibre * bundle;
		float trail_m = 0.7 + 9.0 * pow(fibre * 0.6 + bundle * 0.4, 4.0);
		float curl = 1.0 - smoothstep(0.45, 1.0, abs(off_tip) / (off_tip < 0.0 ? hang_m : trail_m));
		// Its foot boils.
		float boil = strands(vec2(along_m / 9.0 - TIME * 0.35, at_m.y / 5.0));
		float foot = 1.0 - smoothstep(0.5, 1.5, -ahead_m + (boil - 0.5) * 1.6);
		float banks = (1.0 - smoothstep(0.4, 1.3, to_edge + (boil - 0.5) * 1.4)) * body;
		breaks = max(max(curl, drawn_out), max(foot, banks * 0.8));
		// Where it breaks its foam is heaped, light on the tops and brown in the hollows; the streaks lie flat.
		float heaps = max(max(curl, foot), banks);
		vec2 heap = vec2(along_m - TIME * 2.5, at_m.y);
		vec2 froths = heap / 2.3 + 0.31;
		froth = mix(0.62, texture(water_foam, heap / 5.7).r * 0.5 + texture(water_foam, froths).r * 0.5, heaps);
		hollows = vec2(texture(water_foam, froths + vec2(0.03, 0.0)).r, texture(water_foam, froths + vec2(0.0, 0.03)).r) - texture(water_foam, froths).r;
		grain = mix(grain, froth - 0.5, heaps);
		breaks = clamp(breaks + grain * 1.8 * breaks * (1.05 - breaks), 0.0, 1.0);
		breaks = mix(breaks, max(max(curl, foot), max(banks * 0.8, strings * 0.8)), back);
		breaks = clamp(breaks + (froth - 0.5) * 0.5 * breaks * back, 0.0, 1.0);
		w.cover = mix(w.cover, 0.0, comes);
		w.silt = mix(w.silt, mix(BREAKER, HEAD_SILT, back), comes);
		w.stirred = mix(w.stirred, 0.0, comes);
		w.chop = mix(w.chop, 0.12, comes);
		vec2 swells = vec2(lumps - head_lumps(rolling + vec2(0.3, 0.0)), head_lumps(rolling + vec2(0.0, 0.3)) - lumps) / 0.3;
		up = normalize(mix(up, normalize(way_up - (way_along * swells.x + way_side * swells.y) * mix(0.12, 0.8, max(foot, curl)) - (way_along * hollows.x + way_side * hollows.y) * 2.6 * heaps), comes));
	}
	w.swallows = mix(mix(mix(1.6, 6.0, smoothstep(0.0, 0.8, to_edge)), 0.8, thin), 6.0, comes);
	WaterFace f = water_face(w, mat3(way_along, way_side, up), VERTEX, VIEW, SCREEN_UV, FRAGCOORD.xy, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	// Under the lip there is little light.
	ALBEDO = f.albedo * mix(vec3(1.0), COOLS, f.white) * mix(1.0, mix(0.42, 1.12, lumps), roll) * (1.0 - 0.4 * under * (1.0 - thin));
	EMISSION = f.emission;
	NORMAL = f.normal;
	RADIANCE = f.mirror;
	ROUGHNESS = f.rough;
	// The sky lies in it at a flat angle, and little of the walls and the sand.
	float flat_on = smoothstep(0.35, 0.85, 1.0 - abs(dot(VIEW, way_up))) * (1.0 - f.white);
	SPECULAR = mix(f.specular, SKY, flat_on);
	RADIANCE.a *= 1.0 - 0.6 * flat_on;
	BACKLIGHT = f.back * COOLS;
	if (comes > 0.003) {
		// Under its tip the lip is thin, and the daylight behind it comes through, brown-green.
		float shines = smoothstep(-2.4, -0.3, off_tip) * (1.0 - smoothstep(0.0, 1.2, off_tip)) * (1.0 - breaks);
		float day = dot(textureLod(water_scene, SCREEN_UV, 0.0).rgb, vec3(0.33));
		float thick = smoothstep(0.15, 0.65, breaks * (0.25 + froth));
		// Its holes are small and lie in groups.
		float holes = (1.0 - smoothstep(0.10, 0.30, froth + 0.22 * lumps)) * step(0.01, froth);
		vec3 foam = mix(mix(GOLD_FOAM, FROTH, thick), GOLD_FOAM * 0.45, holes) * mix(vec3(1.0), COOLS, back);
		ALBEDO = mix(ALBEDO, mix(f.albedo * (1.0 - 0.35 * face * (1.0 - shines)), foam, breaks), comes);
		EMISSION = mix(EMISSION, (f.emission + day * SHINES * shines) * (1.0 - breaks), comes);
		RADIANCE.a *= 1.0 - breaks * comes;
		ROUGHNESS = mix(ROUGHNESS, mix(0.08, 0.7, breaks), comes);
		SPECULAR = mix(SPECULAR, mix(mix(0.7, SKY, flat_on * back), 0.25, breaks), comes);
		BACKLIGHT = mix(BACKLIGHT, mix(SHINES * shines * 0.5, foam * 0.25, breaks), comes);
	}

	// Over its edge the water licks up the boards in tongues, less where the front has only just arrived.
	float streaks = texture(water_foam, run / vec2(9.0, 5.0) + 0.29).r;
	float climbs = clamp(-over_wall / CLIMBS_M, 0.0, 1.0) * (1.0 - is_wide);
	float film = over_wall < 0.0 && is_wide < 0.5 ? smoothstep(-0.05, 0.10, streaks - 0.25 - climbs * 0.65) * 0.75 * smoothstep(0.3, 3.5, back_m) : 1.0;
	float side = mix(1.0, smoothstep(0.0, 0.35, to_edge + (f.web - 0.5) * 0.9), is_wide);
	// Ahead of its foot only a few thin shreds of foam run, a step away. In the gap it falls in threads, and so does the tip of the lip.
	float shreds = water_white(f.web, 0.34 * smoothstep(-1.2, 0.0, torn), 0.2);
	float tip = smoothstep(LIP_AT_M.y - 1.0, LIP_AT_M.y - 0.3, back_m) * (1.0 - smoothstep(LIP_AT_M.y + 0.2, LIP_AT_M.y + 0.9, back_m)) * (1.0 - clear);
	float torn_off = water_white(f.web, 0.62, 0.2);
	ALPHA = mix(shreds * 0.8, 1.0, smoothstep(-RAGGED_M, RAGGED_M, torn)) * film * side * mix(1.0, torn_off, max(loose, tip * 0.25 * (1.0 - comes))) * shown * water_near(VERTEX);
	float edges = max(comes, (1.0 - smoothstep(EDGE_UNTIL_M.x, EDGE_UNTIL_M.y, ball_back_m)) * (1.0 - smoothstep(3.0, 8.0, back_m)) * (1.0 - is_wide));
	if (edges > 0.003) {
		// Ahead of the water thin tongues of foam run over the boards, each as far as it likes, and leave them wet.
		float lace = texture(water_foam, vec2(at_m.x - TIME * 21.0, at_m.y) / vec2(4.6, 2.1)).r;
		float runs_m = 0.5 + (RUNS_AHEAD_M - 0.8) * pow(strands(vec2(TIME * 0.17, at_m.y / 7.0)) * 0.6 + strands(vec2(TIME * 0.31 + 0.5, at_m.y / 2.7)) * 0.4, 1.7);
		float left = 1.0 - ahead_m / runs_m;
		float sheet = smoothstep(0.0, 0.2, left - (1.0 - lace) * 0.9);
		float wet = 0.45 * smoothstep(0.0, 0.5, left);
		float stands_here = 1.0 - smoothstep(-0.10, 0.12, ahead_m + (lace - 0.5) * 0.4);
		ALBEDO = mix(ALBEDO, mix(BREAKER, mix(GOLD_FOAM, FROTH, sheet) * mix(COOLS, vec3(1.0), comes), sheet), edges * (1.0 - stands_here));
		EMISSION *= 1.0 - edges * (1.0 - stands_here);
		ALPHA = mix(ALPHA, max(stands_here, max(sheet * 0.92, wet)) * shown * water_near(VERTEX), edges);
	}
}
