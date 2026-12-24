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
const vec3 HEAD_SILT = vec3(0.112, 0.112, 0.066);
// Water beaten full of air behind the crest is milky, and clears as it runs on.
const vec3 MILK = vec3(0.36, 0.33, 0.25);
// Its patches of foam are larger than a river's.
const float FOAM_SIZE = 0.55;
// The breaker as the ball sees it come: deep brown-green water, and foam only where it breaks, golden with silt where it
// is thin.
const vec3 BREAKER = vec3(0.066, 0.064, 0.034);
const vec3 GOLD_FOAM = vec3(0.50, 0.38, 0.25);
// The tip of its lip, in metres along its surface from the front.
const float TIP_M = 10.6;
// What light is left behind a hand's breadth of silty water.
const vec3 SHINES = vec3(0.62, 0.52, 0.22);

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
	up = max(up, (boards + 0.05) * body * (1.0 - wide));
	float lean = UV2.x * (1.0 - wide) * mix(1.0, 0.2, smoothstep(8.0, 40.0, back_m));
	vec2 off = vec2(across, up - radius_m);
	off = vec2(off.x * cos(lean) - off.y * sin(lean), off.x * sin(lean) + off.y * cos(lean));
	VERTEX.y += bow_up(UV.x, bow) * (1.0 - smoothstep(bow_span.y, bow_span.y + 4.0, UV.x));
	vec3 ahead = cross(vec3(0.0, 1.0, 0.0), side);
	float ragged = smoothstep(0.25, 0.75, textureLod(water_waves, vec2(across / 19.0, TIME * 0.11), 3.0).b);
	float reach = mix(THROWN_M.x, THROWN_M.y, ragged) * (1.0 - open) * edge;
	float out_m = thrown(back_m, reach);
	VERTEX += ahead * out_m;
	// The same all across, or the pattern would kink from one column of the sheet to the next.
	float mean_reach = (THROWN_M.x + THROWN_M.y) * 0.5 * (1.0 - open);
	float mean_out = thrown(back_m, mean_reach);
	extra_m = deep_m + (back_m < LIP_AT_M.y ? mean_out : 2.0 * mean_reach - mean_out);
	VERTEX += side * (off.x + sin(lean) * flat_m * 0.5) + vec3(0.0, off.y + radius_m, 0.0);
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

	// Behind the crest the foam lies in patches that tear open into nets, and only where the water runs smooth again are they
	// drawn out into strings along the current, with dark water between.
	float wake_m = max(back_m - LIP_AT_M.y, 0.0);
	float patches = texture(water_foam, run / vec2(23.0, 11.0) + 0.37).r * 0.6 + texture(water_foam, run / vec2(6.1, 4.7) + 0.11).b * 0.4;
	float strings = texture(water_foam, run / vec2(90.0, 8.0)).r * 0.55 + texture(water_foam, run / vec2(37.0, 4.6) + 0.37).b * 0.45;
	float fine = texture(water_foam, run / vec2(6.4, 3.1) + 0.71).g;
	float cover = 0.70 * smoothstep(0.50, 0.90, strings + (drift - 0.5) * 0.35) * smoothstep(8.0, 34.0, wake_m);
	float nets = mix(0.74, 0.10, smoothstep(0.5, 11.0, wake_m)) + (patches - 0.5) * 1.9 * smoothstep(0.0, 3.0, wake_m);
	cover = max(cover, clamp(nets, 0.0, 1.0) * (1.0 - smoothstep(12.0, 34.0, wake_m + (drift - 0.5) * 14.0)));
	// It gathers along the boards.
	cover = max(cover, 0.75 * (1.0 - smoothstep(0.1, 1.3, to_edge + (patches - 0.5) * 3.2)) * body);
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
	vec2 rolling = vec2(back_m + extra_m, at_m.y);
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
	float beaten = head * (1.0 - face) * (1.0 - smoothstep(3.0, 22.0, wake_m + (patches - 0.5) * 22.0));
	w.silt = mix(HEAD_SILT * (1.0 + 1.1 * thin), MILK, 0.8 * beaten);
	w.stirred = 1.0 - max(0.8 * head, beaten);
	// Silt is dark where it is deep, and lighter where it runs thin over the boards.
	w.crest = mix(0.62, 0.10, smoothstep(0.0, 2.2, to_edge)) + ridges.z * 0.8;
	w.coarse = 0.7 * roll;
	w.airy = mix(0.55, 0.9, max(roll, face));
	w.gloss = 1.0;
	// Until it reaches the ball the breaker is drawn on its own: past the ball it is the water he rides.
	float comes = (1.0 - clear) * (1.0 - smoothstep(-2.0, 3.0, ball_back_m)) * (1.0 - smoothstep(16.0, 32.0, back_m + (drift - 0.5) * 12.0)) * (1.0 - is_wide);
	float breaks = 0.0;
	float off_tip = back_m + extra_m - TIP_M;
	if (comes > 0.003) {
		// Strands hang from the lip down its face, others trail back from it over the shoulder, each as long as it likes.
		float hang_m = 0.35 + 3.4 * pow(strands(vec2(run.x / 170.0, at.y / 13.0)), 1.6);
		float trail_m = 0.5 + 11.0 * pow(strands(vec2(run.x / 190.0 + 0.4, at.y / 9.0)), 2.2);
		float curl = 1.0 - smoothstep(0.5, 1.0, abs(off_tip) / (off_tip < 0.0 ? hang_m : trail_m));
		// Long streaks that the current draws up the face and over the lip.
		float broad = strands(vec2(run.x / 120.0 + 0.2, at.y / 7.5));
		float narrow = strands(vec2(run.x / 60.0 + 0.7, at.y / 3.9));
		float drawn_out = 0.9 * smoothstep(0.64, 0.84, broad * 0.68 + narrow * 0.32);
		// Its foot boils.
		float boil = strands(vec2(back_m / 13.0 - TIME * 0.35, at.y / 8.0));
		float foot = 1.0 - smoothstep(0.4, 1.5, back_m + (boil - 0.5) * 2.4);
		float banks = 0.8 * (1.0 - smoothstep(0.05, 0.8, to_edge + (narrow - 0.5) * 1.8)) * body;
		breaks = max(max(curl, drawn_out), max(foot, banks));
		float lace = texture(water_foam, run / vec2(8.0, 3.2)).r;
		breaks = smoothstep(0.28, 0.66, breaks + (lace - 0.5) * 1.5 * breaks * (1.0 - breaks));
		w.cover = mix(w.cover, 0.0, comes);
		w.silt = mix(w.silt, BREAKER, comes);
		w.stirred = mix(w.stirred, 0.0, comes);
		w.chop = mix(w.chop, 0.16, comes);
		vec2 swells = vec2(lumps - head_lumps(rolling + vec2(0.3, 0.0)), head_lumps(rolling + vec2(0.0, 0.3)) - lumps) / 0.3;
		up = normalize(mix(up, normalize(way_up - (way_along * swells.x + way_side * swells.y) * mix(0.45, 1.1, breaks)), comes));
	}
	w.swallows = mix(mix(mix(1.2, 2.6, smoothstep(0.0, 1.0, to_edge)), 0.8, thin), 2.2, comes);
	WaterFace f = water_face(w, mat3(way_along, way_side, up), VERTEX, VIEW, SCREEN_UV, FRAGCOORD.xy, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	// Under the lip there is little light.
	ALBEDO = f.albedo * mix(1.0, mix(0.42, 1.12, lumps), roll) * (1.0 - 0.4 * under * (1.0 - thin));
	EMISSION = f.emission;
	NORMAL = f.normal;
	RADIANCE = f.mirror;
	ROUGHNESS = f.rough;
	SPECULAR = f.specular;
	BACKLIGHT = f.back;
	if (comes > 0.003) {
		// Under its tip the lip is thin, and what stands behind it shines through.
		float shines = exp(-abs(off_tip + 0.5) / 1.3) * (1.0 - breaks);
		vec3 behind = textureLod(water_scene, clamp(SCREEN_UV + f.normal.xy * 0.03, 0.001, 0.999), 0.0).rgb;
		vec3 foam = mix(GOLD_FOAM, CREAM, smoothstep(0.35, 1.0, breaks * (0.45 + 0.55 * lumps))) * mix(0.58, 1.08, lumps);
		ALBEDO = mix(ALBEDO, mix(f.albedo * (1.0 - 0.35 * face * (1.0 - shines)), foam, breaks), comes);
		EMISSION = mix(EMISSION, (f.emission + behind * SHINES * shines * 0.7) * (1.0 - breaks), comes);
		RADIANCE.a *= 1.0 - breaks * comes;
		ROUGHNESS = mix(ROUGHNESS, mix(0.08, 0.7, breaks), comes);
		SPECULAR = mix(SPECULAR, mix(0.7, 0.25, breaks), comes);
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
	// The lip has no edge: it is torn into strands and drops.
	float notch = 1.5 * smoothstep(0.42, 0.85, strands(vec2(TIME * 0.13, at_m.y / 5.0))) + 0.5 * smoothstep(0.45, 0.8, strands(vec2(TIME * 0.29, at_m.y / 1.9)));
	side *= mix(1.0, smoothstep(-0.12, 0.12, abs(off_tip) - notch + 0.1), comes);
	ALPHA = mix(shreds * 0.8, 1.0, smoothstep(-RAGGED_M, RAGGED_M, torn)) * film * side * mix(1.0, torn_off, max(loose, tip * 0.25 * (1.0 - comes))) * shown * water_near(VERTEX);
}
