// The river a park is left on. UV is metres along the current from the gate and metres across, UV2 the depth of the
// bed under this point and the metres to the nearer bank.
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#define WATER_SEES
#include "res://assets/shaders/water_body.gdshaderinc"
#include "res://assets/shaders/water_surge.gdshaderinc"

uniform float motion = 1.0;
uniform float front = 0.0;
uniform float roll_over = 1e6;
uniform float flow_mps = 16.0;
uniform float keep_center = 0.0;
// Where water falls into it: metres downstream, metres across, and how far its foam boils round there.
uniform vec3 lands = vec3(-1e4, 0.0, 1.0);
// Half the width of what comes down there. Along its sides the water boils too, back to where it begins.
uniform float beside_m = 0.0;

// How white it gets where it falls steeply.
uniform float tumbles : hint_range(0.0, 1.0) = 1.0;
// Upstream of here it has run out.
uniform float tail = -1e4;
// 1 for a sheet that lies open on sand: its edge wanders, it is a film there and the sand beside it is wet.
uniform float shelves : hint_range(0.0, 1.0) = 0.0;
// How dark the ground still is where it has run out, 0 to 1.
uniform float damp : hint_range(0.0, 1.0) = 0.0;
// The wave at its front: metres high, none at 0, and 1 while it hurts. Only then is it brown.
uniform float lip_m = 0.0;
// How much foam the wave leaves behind its front, 0 to 1. Its own rim is always white.
// 1 for a river's waves, less for a thin sheet over the ground.
uniform float rough_m : hint_range(0.0, 1.0) = 1.0;
// A wave that stands over its bed comes down to it within this many metres of its front. 0 for water that lies on the bed.
uniform float falls_m = 0.0;
// How wide its sides are. There and at its top it is torn, the slope between them stays smooth.
uniform float flank_m = 1.0;
// How much of its height it still has, and 1 where it is full of air and shows light green.
uniform float upright : hint_range(0.0, 1.0) = 1.0;
uniform float airy : hint_range(0.0, 1.0) = 0.0;
// 1 where shallow water over red ground still has to read as clear green water and not as mud.
uniform float greens : hint_range(0.0, 1.0) = 0.0;
uniform float froths : hint_range(0.0, 1.0) = 1.0;
// Metres downstream of a wave that runs over water already standing here. Without one the front itself is the wave.
uniform float wave = -1e4;
uniform float hurts : hint_range(0.0, 1.0) = 0.0;
// 1 while it is drawn but does not carry yet: it leaves a ball that stands in its way dry.
uniform float spares : hint_range(0.0, 1.0) = 0.0;
// The part of its bed it runs in: metres across to the middle, half its width where it starts, how much that grows with every
// metre, and how far downstream it starts.
uniform vec4 lane = vec4(0.0, 1e4, 0.0, 0.0);

// The ground of the lane is dark and wet this many metres from the gate on, before any water runs over it. Its two sides
// are runs of pale foam, exactly as far apart as what will carry, and they come first.
uniform float soaks_m = 0.0;
// Water pressed through a shut gate runs on through what stands here: metres across to its middle, half its width, how many
// metres it has come, and how white it is, 0 to 1.
uniform vec4 stream = vec4(0.0, 1.0, 0.0, 0.0);

// Fast water full of air throws light back.
const vec3 AIRED = vec3(0.105, 0.215, 0.140);
// Shallow water over red ground: its own green, and what it keeps of the red it mirrors.
const vec3 LEAFY = vec3(0.055, 0.150, 0.075);
const vec3 LEAFY_MIRROR = vec3(0.80, 1.0, 0.90);
// Foam in the shade of the dam, where the light is warm: this keeps it white.
const vec3 WHITER = vec3(1.20, 1.36, 1.46);
const vec3 MILKY = vec3(0.330, 0.450, 0.380);

// Water that runs out breaks into threads along the current over this many metres. GateWater.THINS_M is the same.
const float THINS_M = 18.0;
const vec3 WET = vec3(0.060, 0.034, 0.020);
const float WET_M = 1.6;
const float SHELF_M = 9.0;
const vec3 RUNNEL = vec3(0.66, 0.60, 0.47);
const float RUNNEL_M = 1.9;
const float RUNNEL_LEADS_M = 6.0;
// How much of the sand the wet lane hides, and how smooth the puddles in it lie.
const float SOAKED_COVERS = 0.92;
const float PUDDLES_ROUGH = 0.30;

const float STANDING_M = 10.0;
const float STANDING_HIGH_M = 0.30;

varying vec2 at_m;
varying vec2 bank;
varying mat3 frame;
varying vec3 place;

float wave_m() {
	return wave > -9e3 ? wave : front;
}

float wave_high(vec2 at, float t, float lod) {
	float past = surge_past(wave_m() - at.x, at.y, t);
	return lip_m * surge_lift(past, surge_lumps(past, at.y, t, lod));
}

// 1 where a standing wave is thrown up and torn: over its top and down its sides. 0 on the slope that carries.
float torn_rim() {
	return max(1.0 - smoothstep(-1.0, 4.5, at_m.x), 1.0 - smoothstep(flank_m * 0.7, flank_m * 1.3, bank.y));
}

// 1 on the back of a standing wave, the side towards the gates. That is a wall of foam, the slope before it is green.
float back_wall() {
	return falls_m > 0.0 ? 1.0 - smoothstep(-2.0, 0.5, at_m.x) : 0.0;
}

// Lets a standing wave down to its bed near its front. Its surface leans on over the front, so the light sees a breaker.
void break_down(inout vec3 at, inout vec3 up, inout vec3 way, float t) {
	float past = surge_past(wave_m() - at_m.x, at_m.y, t);
	float k = clamp(past / falls_m, 0.0, 1.0);
	float high = max(at.y, 0.0);
	float keeps = upright * k * (2.0 - k);
	float along = way.y / max(length(way.xz), 0.05) * keeps - high * upright * 2.0 * (1.0 - k) / falls_m * step(k, 0.999);
	float aside = -up.x / max(up.y, 0.05) * keeps;
	at.y -= high * (1.0 - keeps);
	way = normalize(vec3(0.0, along, -1.0));
	up = normalize(vec3(-aside, 1.0, along));
}

void vertex() {
	at_m = UV;
	bank = UV2;
	if (falls_m > 0.0) {
		break_down(VERTEX, NORMAL, TANGENT, TIME * motion);
		BINORMAL = normalize(cross(NORMAL, TANGENT));
	}
	vec2 run = at_m - vec2(TIME * motion * flow_mps, 0.0);
	float deep = smoothstep(0.1, 1.2, bank.x);
	VERTEX += NORMAL * (water_lift(run * vec2(0.8, 1.0), 4.0, 3.0) * 1.4 + water_standing(at_m, STANDING_M, STANDING_HIGH_M).x) * deep;
	if (falls_m > 0.0) {
		float lump = textureLod(water_foam, vec2((at_m.x - TIME * motion * 9.0) / 44.0, at_m.y / 17.0), 5.6).g;
		VERTEX += NORMAL * (smoothstep(0.25, 0.75, lump) - 0.35) * 1.5 * torn_rim() * upright;
		// The two ends of its crest hang lower and ragged. The slope that carries keeps its height.
		float ends = (1.0 - smoothstep(flank_m, flank_m + 4.0, bank.y)) * (1.0 - smoothstep(-2.0, 4.0, at_m.x));
		VERTEX.y -= max(VERTEX.y, 0.0) * ends * (0.08 + 0.34 * lump);
	}
	if (lip_m > 0.0) {
		VERTEX += NORMAL * wave_high(at_m, TIME * motion, 6.5);
	}
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mat3 to_view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	frame = mat3(normalize(to_view * TANGENT), normalize(to_view * BINORMAL), normalize(to_view * NORMAL));
}

void fragment() {
	float shown = mix(chase_coverage(VERTEX, VIEW_MATRIX), 1.0, keep_center);
	float t = TIME * motion;
	vec2 run = at_m - vec2(t * flow_mps, 0.0);
	float back = lip_m > 0.0 ? surge_past(front - at_m.x, at_m.y, t) : front - abs(at_m.x) + (texture(water_foam, vec2(at_m.y / 11.0, t * 0.17)).r - 0.5) * 7.0;
	if (lip_m > 0.0) {
		back += (texture(water_foam, at_m.yx / vec2(9.0, 7.0) + vec2(0.0, t * 0.2)).r - 0.5) * 2.4;
	}
	float left = at_m.x - tail + (texture(water_foam, vec2(at_m.y / 7.0, t * 0.13 + 0.4)).r - 0.5) * 6.0;
	float side_m = lane.y + lane.z * max(at_m.x - lane.w, 0.0) - abs(at_m.y - lane.x);
	float thin = 0.0;
	if (tail > -9e3) {
		float threads = smoothstep(0.25, 0.75, textureLod(water_foam, at_m / vec2(47.0, 11.0) + 0.17, 4.5).r * 0.7 + textureLod(water_foam, at_m / vec2(19.0, 5.0) + 0.58, 3.5).g * 0.3);
		left = at_m.x - tail - threads * THINS_M;
		thin = 1.0 - smoothstep(0.0, 7.0, left);
		side_m += (textureLod(water_foam, at_m / vec2(31.0, 21.0) + 0.31, 5.0).r - 0.6) * 9.0;
	}
	float shore = min(bank.y, side_m);
	if (shelves > 0.0) {
		shore += (textureLod(water_foam, at_m / vec2(17.0, 13.0) + 0.44, 4.0).r - 0.5) * 3.0 + (textureLod(water_foam, at_m / 4.3, 2.0).g - 0.5) * 0.6;
		thin = max(thin, 1.0 - smoothstep(0.0, SHELF_M, shore));
	}
	// Dry is what no water has reached, and what the last one has left again.
	float edge_m = lane.y - abs(at_m.y - lane.x);
	float comes = soaks_m - at_m.x - RUNNEL_LEADS_M * smoothstep(0.0, lane.y * 0.6, edge_m);
	float soaked = shelves * step(0.001, soaks_m) * max(step(back, 0.0), step(left, 0.0)) * step(0.0, comes) * step(0.0, edge_m);
	shore = mix(shore, edge_m, soaked);
	float dries = mix(mix(1.0, damp, step(left, 0.0)), 1.0, soaked);
	float wet = shelves * max(max(step(left, 0.0) * damp, step(shore, 0.0)), soaked);
	back = mix(back, comes, soaked);
	shown *= mix(1.0, smoothstep(2.0, 4.5, distance(place, horde_sight_ball.xyz)), spares * step(0.001, horde_sight_ball.w));
	if (back < 0.0 || shown <= 0.0 || (left < 0.0 || side_m < 0.0) && wet <= 0.0 || shore < -WET_M * shelves && shelves > 0.0) {
		discard;
	}
	// Its edges run out over the ground and over the water already there, they do not cut into it.
	if (falls_m > 0.0 && dot(VIEW, frame[2]) > 0.0) {
		float thick_m = water_gap(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX) * dot(VIEW, frame[2]);
		shown *= smoothstep(0.30, 0.80, thick_m);
	}
	// Against what stands behind it, its rim is shreds and drops and no line.
	float rim = falls_m > 0.0 ? torn_rim() : 0.0;
	if (rim > 0.0) {
		float shreds = texture(water_foam, run / vec2(7.0, 3.1) + 0.19).r * 0.65 + texture(water_foam, run / vec2(2.6, 1.7)).g * 0.35;
		shown *= mix(1.0, smoothstep(0.0, 0.10, abs(dot(VIEW, frame[2])) + (shreds - 0.62) * 0.75), rim);
	}
	// From under or inside a standing wave one sees out: only thin bright streaks are drawn. What is clear is left out
	// altogether, because this water writes its depth and would hide the danger marks and the ball's glass behind it.
	if (wet > 0.0) {
		ALBEDO = WET;
		ROUGHNESS = 0.5;
		SPECULAR = mix(0.35, 0.12, soaked);
		NORMAL = frame[2];
		ALPHA = dries * smoothstep(-WET_M, 0.0, shore) * smoothstep(-0.02, 0.08, bank.x) * smoothstep(0.0, 3.0, back) * shown;
		float flecks = texture(water_foam, run / vec2(13.0, 3.0) + 0.61).r;
		float runnel = soaked * (1.0 - smoothstep(RUNNEL_M * 0.6, RUNNEL_M * 1.2, edge_m + (flecks - 0.5) * 0.8));
		ALBEDO = mix(WET * mix(1.0, 0.6, soaked), RUNNEL * mix(0.7, 1.1, smoothstep(0.35, 0.7, flecks)), runnel);
		ALPHA *= mix(mix(0.55, SOAKED_COVERS, soaked), 0.93, runnel);
		float puddles = soaked * (1.0 - runnel) * smoothstep(0.60, 0.85, textureLod(water_foam, at_m / vec2(23.0, 11.0) + 0.27, 3.0).r);
		ROUGHNESS = mix(ROUGHNESS, PUDDLES_ROUGH, puddles);
		SPECULAR = mix(SPECULAR, 0.35, puddles);
	} else if (falls_m > 0.0 && dot(VIEW, frame[2]) < -0.04) {
		float streaks = texture(water_foam, run / vec2(38.0, 4.0) + 0.37).b * 0.6 + texture(water_foam, run / vec2(90.0, 9.0)).r * 0.4;
		float shimmer = smoothstep(0.55, 0.80, streaks) * smoothstep(0.0, 0.5, back) * smoothstep(0.0, 1.5, left) * shown * water_near(VERTEX);
		if (shimmer < 0.05) {
			discard;
		}
		ALBEDO = vec3(0.46, 0.66, 0.58);
		BACKLIGHT = ALBEDO;
		NORMAL = -frame[2];
		ROUGHNESS = 0.7;
		SPECULAR = 0.2;
		ALPHA = 0.3 * shimmer;
	} else {
		vec3 swell = water_wave(run * vec2(0.8, 1.0), 4.0);
		vec2 stands = water_standing(at_m, STANDING_M, STANDING_HIGH_M);
		float level = abs(dot(frame[2], VIEW_MATRIX[1].xyz));
		float steep = smoothstep(0.13, 0.42, sqrt(max(1.0 - level * level, 0.0)));
		float drift = texture(water_waves, run / vec2(61.0, 27.0)).b;
		WaterRun w = water_run(at_m, t * flow_mps, mix(2.2, 4.5, airy));
		w.lean = (swell.xy * 1.4 + vec2(stands.y, 0.0)) * smoothstep(0.1, 1.2, bank.x);
		w.chop = rough_m;
		w.cover = 0.06 * smoothstep(0.5, 0.75, drift) + steep * tumbles * (0.45 + 0.35 * smoothstep(0.05, 0.38, stands.x));
		w.cover += 0.22 * (1.0 - smoothstep(0.0, 1.2, shore + (drift - 0.5) * 2.0));
		float past_m = at_m.x - lands.x;
		float off = max(past_m, 0.0) / lands.z;
		if (lip_m > 0.0) {
			// Only along the edge of what comes down: under it nobody sees foam, and it would hide the marks there.
			float aside_m = abs(at_m.y - lands.y) - beside_m;
			float under_m = max(min(-aside_m, -past_m), 0.0);
			off = length(vec2(off * 2.0, max(aside_m, 0.0) / mix(5.0, 8.0, smoothstep(-12.0, 3.0, past_m)))) + under_m / 3.0;
		}
		w.cover += (lip_m > 0.0 ? 0.5 : 0.8) * (1.0 - smoothstep(0.1, 1.0, off + (drift - 0.5) * (lip_m > 0.0 ? 1.5 : 0.8)));
		// Steep fast water is full of air: it throws green light back, and runs in long white strings.
		float aired = lip_m > 0.0 ? max(steep, airy) : 0.0;
		w.silt = mix(mix(OLIVE, LEAFY, greens), AIRED, aired);
		w.chop *= 1.0 - 0.6 * aired;
		w.gloss = 1.0 - 0.15 * aired - 0.4 * greens;
		float milky = 0.0;
		if (aired > 0.0) {
			float strings = texture(water_foam, run / vec2(90.0, 9.0)).r * 0.65 + texture(water_foam, run / vec2(38.0, 4.0) + 0.37).b * 0.35;
			w.cover = max(w.cover * (1.0 - 0.5 * aired), aired * smoothstep(0.42, 0.90, strings) * 0.72);
			milky = aired * smoothstep(0.25, 0.75, strings);
		}
		// Its foam is fine, and finest where it is torn.
		if (lip_m > 0.0) {
			float fine = texture(water_foam, run / vec2(5.2, 1.7) + 0.71).g;
			w.cover += (fine - 0.5) * 0.7 * smoothstep(0.02, 0.2, w.cover) + rim * (0.30 + (fine - 0.5) * 0.5) + 0.35 * rim * (1.0 - smoothstep(0.0, 3.5, at_m.x));
		}
		if (stream.w > 0.0) {
			float in_m = stream.y - abs(at_m.y - stream.x) + (drift - 0.5) * 0.6;
			float flecks = smoothstep(0.50, 0.80, texture(water_foam, run / vec2(41.0, 5.0) + 0.23).r);
			float rope = 1.0 - smoothstep(0.5, 1.7, abs(in_m));
			w.cover = max(w.cover, stream.w * smoothstep(0.0, 8.0, stream.z - at_m.x) * max(0.80 * rope, 0.42 * flecks * step(0.0, in_m)));
		}
		w.crest = smoothstep(-0.25, 0.45, swell.z + stands.x);
		float shade = 1.0;
		float wall = back_wall();
		if (wall > 0.0) {
			// Thick ropes of foam thrown up over the crest. The dark between them shows how steep it is.
			float ropes = texture(water_foam, run / vec2(23.0, 4.6) + 0.53).r * 0.6 + texture(water_foam, run / vec2(7.5, 2.1) + 0.11).g * 0.4;
			w.cover = mix(w.cover, 0.62 + 0.45 * smoothstep(0.25, 0.65, ropes), wall);
			shade = mix(1.0, mix(0.66, 1.10, smoothstep(0.25, 0.70, ropes)), wall);
		}
		float past = lip_m > 0.0 ? surge_past(wave_m() - at_m.x, at_m.y, t) : -1.0;
		if (past > 0.0 && past < 60.0) {
			// Over water that already stands here its foam frays out ahead. A front on dry ground ends where the water ends.
			float frays = wave > -9e3 ? smoothstep(0.0, 3.2, past + (texture(water_foam, run / vec2(6.4, 3.1) + 0.43).g - 0.55) * 4.5) : 1.0;
			w.stirred = hurts * (1.0 - smoothstep(6.0, 18.0, past));
			w.cover = max(w.cover, surge_cover(past, run, w.stirred) * mix(1.0, froths, smoothstep(1.0, 6.0, past)) * frays);
			// Air in the water throws green light back.
			w.silt = mix(w.silt, AIRED, (1.0 - 0.7 * smoothstep(8.0, 60.0, past)) * frays);
			if (past < 14.0) {
				float high = wave_high(at_m, t, 4.5);
				w.lean += (vec2(wave_high(at_m + vec2(0.4, 0.0), t, 4.5), wave_high(at_m + vec2(0.0, 0.4), t, 4.5)) - high) / 0.4;
				float lumps = surge_lumps(past, at_m.y, t, 3.0);
				w.crest = mix(w.crest, lumps, w.stirred);
				shade *= mix(1.0, mix(0.62, 1.12, lumps), frays * (1.0 - smoothstep(6.0, 14.0, past)));
			}
		}
		w.silt = mix(w.silt, MILKY, milky * 0.75 * (1.0 - w.stirred));
		w.swallows = (1.3 + 1.3 * w.stirred + aired + 3.5 * greens * (1.0 - w.stirred)) * (1.0 - 0.92 * thin * (1.0 - w.stirred)) * (1.0 + 0.6 * shelves * smoothstep(8.0, 19.0, shore));
		// Where it is a film only, its last foam lies along its edge and those of its threads.
		w.cover = max(w.cover, shelves * 0.46 * (1.0 - smoothstep(0.2, 1.6, min(left, shore))));
		WaterFace f = water_face(w, frame, VERTEX, VIEW, SCREEN_UV, FRAGCOORD.xy, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
		// Foam on a front that hurts is mud whipped up.
		vec3 mud = mix(vec3(1.0), vec3(0.62, 0.44, 0.30), w.stirred * f.white) * shade * mix(vec3(1.0), WHITER, (falls_m > 0.0 ? airy : step(0.001, lip_m)) * (1.0 - w.stirred));
		ALBEDO = min(f.albedo * mud, vec3(0.92));
		EMISSION = f.emission;
		NORMAL = f.normal;
		RADIANCE = f.mirror * vec4(mix(vec3(1.0), LEAFY_MIRROR, greens * (1.0 - w.stirred)), 1.0);
		ROUGHNESS = f.rough;
		SPECULAR = f.specular;
		BACKLIGHT = f.back * mud;
		// The race fans out into the reservoir and leaves a broken ribbon of foam.
		float pool = smoothstep(roll_over, roll_over + 30.0, at_m.x);
		float fray = smoothstep(0.0, 0.5, shore + (f.web - 0.5) * 1.4 * (1.0 - shelves)) * smoothstep(-0.02, 0.08, bank.x);
		ALPHA = fray * mix(1.0, f.white * 0.6, pool) * smoothstep(0.0, lip_m > 0.0 ? 0.5 : 1.5, back) * smoothstep(0.0, 1.5, left) * shown * water_near(VERTEX);
	}
}
