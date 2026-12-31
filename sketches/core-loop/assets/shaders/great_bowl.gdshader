shader_type spatial;
// The ground of the last bowl and of the climb out of it. The floor is old paving, worn and quiet: what rolls on it must read
// from anywhere. The walls are cooled lava that was cut into terraces, held by buttresses of brick. Over the hearth the wall is
// black with smoke, over the basin it is white with what the water left. VERTEX is in the bowl's own metres, its middle at 0.
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/groove.gdshaderinc"

// Linear colours.
const vec3 PAVING = vec3(0.150, 0.138, 0.128);
const vec3 PAVING_WORN = vec3(0.225, 0.205, 0.184);
const vec3 LAVA = vec3(0.098, 0.099, 0.106);
const vec3 LAVA_PALE = vec3(0.180, 0.180, 0.186);
const vec3 TREAD = vec3(0.225, 0.218, 0.212);
const vec3 BRICK = vec3(0.340, 0.196, 0.120);
const vec3 BRICK_DARK = vec3(0.175, 0.105, 0.072);
const vec3 JOINT = vec3(0.030, 0.030, 0.036);
const vec3 BRONZE = vec3(0.190, 0.120, 0.058);
const vec3 SALT = vec3(0.340, 0.360, 0.375);
const vec3 SOOT = vec3(0.014, 0.013, 0.015);
const vec3 MORNING = vec3(0.52, 0.62, 0.74);

// A terrace is so high, and this much of it is its step.
const float TERRACE_M = 8.0;
const float STEP_SHARE = 0.34;
const float COLUMN_M = 3.4;
const float BUTTRESSES = 24.0;
const float BUTTRESS_HALF = 3.6;
const float RIM_M = 233.0;
// Higher than this lies only the open land round it.
const float LAND_Y = 96.0;

uniform vec2 mouths[3];
// How far the morning is. It comes in low, down the climb, and falls on what looks that way.
uniform float dawn = 0.0;
const vec3 MORNING_FROM = vec3(0.0, 0.36, 0.93);
// How much light stands behind each, and how far from the middle its bricks are.
uniform vec3 lit = vec3(0.0);
uniform float door_m = 137.0;
// How much the two strips glow that lead the great ball from its ring to each mouth.
uniform vec3 way_lit = vec3(0.0);
const float WAY_HALF = 9.0;
// x, z, and half its sides.
uniform vec4 hearth = vec4(-70.0, 0.0, 17.0, 15.0);
uniform vec4 basin = vec4(66.0, 0.0, 23.0, 22.0);
// The great ball's own round, worn into the floor. It is as bright as this, and its strips glow while it is what the fight is about.
uniform float round_m = 88.0;
uniform float bed_bright = 0.72;
uniform float ring_lit = 0.0;
// goal: the ring the great ball belongs in, and then the ways to the mouths that are still shut
const vec3 LIT = vec3(1.0, 0.42, 0.06);
// The round room at the end of the climb: its middle, how high its floor lies and how far that is from here.
uniform vec3 end_room = vec3(0.0, 70.0, 444.0);
uniform float water_y = 5.2;
uniform float motion = 1.0;

varying vec3 at;
varying vec3 up;

void vertex() {
	at = VERTEX;
	up = NORMAL;
}

float ruled(float off, float half_m, float pixel) {
	return (1.0 - smoothstep(half_m, half_m + pixel, off)) * clamp(half_m * 2.0 / pixel, 0.0, 1.0);
}

void fragment() {
	vec2 p = at.xz;
	float r = length(p);
	float turn = atan(p.x, p.y);
	float pixel = max(length(dFdx(at)), length(dFdy(at))) + 0.004;
	float near = 1.0 - smoothstep(0.12, 0.60, pixel);
	float broad = world_patch(p * 0.045) * 0.6 + world_patch(p * 0.13 + 9.0) * 0.4;
	float small = mix(0.5, world_patch(vec2(p.x + p.y * 0.6, at.y * 1.4 + p.y) * 1.9), near);
	vec3 bent = up;
	float rough = 0.9;

	// --- the floor ---
	// Rings of big slabs, each ring laid half a slab on from the last. In the ways the slabs lie square.
	float in_way = (p.y > end_room.z - 60.0 ? 0.0 : 1.0) * smoothstep(96.0, 104.0, abs(p.y)) * (1.0 - smoothstep(24.0, 30.0, abs(p.x)));
	float ring_no = floor(r / 7.0 + 0.5);
	float slabs = max(6.0, floor(ring_no * 4.0));
	vec2 slab = in_way > 0.5 ? vec2(p.x / 6.0 + 0.5, p.y / 7.0 + 0.5 * mod(floor(p.x / 6.0 + 0.5), 2.0)) : vec2(turn / TAU * slabs + 0.5 * mod(ring_no, 2.0), r / 7.0 + 0.5);
	vec2 slab_m = in_way > 0.5 ? vec2(6.0, 7.0) : vec2(TAU * r / slabs, 7.0);
	vec2 gap = (0.5 - abs(fract(slab) - 0.5)) * slab_m;
	float own = world_grain(floor(slab) + 3.0);
	vec3 floor_look = mix(PAVING, PAVING_WORN, clamp(0.15 + 0.75 * broad + 0.22 * (own - 0.5) + 0.25 * (small - 0.5), 0.0, 1.0));
	floor_look = mix(floor_look, JOINT, 0.55 * near * max(ruled(gap.x, 0.05, pixel), ruled(gap.y, 0.05, pixel)));
	// Twelve thin rays of bronze from the raised middle to the ring.
	float ray = abs(fract(turn / TAU * 12.0 + 0.5) - 0.5) * TAU * r / 12.0;
	float rays = ruled(ray, 0.16, pixel) * smoothstep(29.0, 30.0, r) * (1.0 - smoothstep(76.0, 77.0, r));
	rays = max(rays, ruled(abs(r - 30.0), 0.22, pixel));
	floor_look = mix(floor_look, BRONZE * (0.7 + 0.6 * broad), rays * 0.8);

	// --- the walls ---
	float high = at.y / TERRACE_M + 0.10 * (world_patch(p * 0.06) - 0.5);
	float in_step = fract(high);
	float edge = pixel / TERRACE_M * 1.5;
	float tread = smoothstep(1.0 - STEP_SHARE - edge, 1.0 - STEP_SHARE + edge, in_step) * (1.0 - smoothstep(1.0 - edge, 1.0, in_step));
	vec2 outward = p / max(r, 0.01);
	vec2 steep = length(up.xz) > 0.02 ? normalize(up.xz) : -outward;
	// The columns the lava cooled into.
	float along = dot(p, vec2(-steep.y, steep.x));
	along = abs(p.x) < 60.0 && abs(p.y) > 100.0 ? p.y : turn * 150.0;
	float column = along / COLUMN_M + 0.35 * floor(high);
	float face = fract(column) - 0.5;
	vec2 sideways = vec2(-steep.y, steep.x);
	vec3 riser_up = normalize(vec3(steep.x, 0.22, steep.y) + vec3(sideways.x, 0.0, sideways.y) * face * 1.1 * near);
	vec3 riser = mix(LAVA, LAVA_PALE, clamp(0.10 + 0.55 * broad + 0.35 * (world_grain(vec2(floor(column), floor(high))) - 0.5) + 0.3 * (small - 0.5), 0.0, 1.0));
	riser = mix(riser, JOINT * 0.6, 0.7 * near * ruled(abs(abs(face) - 0.5) * COLUMN_M, 0.07, pixel));
	// Rubbed pale along the edge of every step, dark in the corner at its back.
	float lip = 1.0 - smoothstep(0.0, 0.10 + edge, abs(in_step - (1.0 - STEP_SHARE)));
	riser = mix(riser, TREAD * 1.25, lip * 0.6);
	riser *= mix(0.6, 1.0, smoothstep(0.0, 0.16, in_step));
	vec3 step_look = TREAD * (0.75 + 0.45 * broad + 0.25 * (small - 0.5));
	vec3 wall = mix(riser, step_look, tread);
	vec3 wall_up = mix(riser_up, vec3(0.0, 1.0, 0.0), tread * 0.85);

	// Buttresses, from the floor to the arcade on the rim.
	float bay = turn / TAU * BUTTRESSES;
	float off = (fract(bay) - 0.5) * TAU * r / BUTTRESSES;
	float clear = smoothstep(30.0, 34.0, abs(p.x));
	for (int i = 0; i < 3; i++) {
		vec2 way = normalize(mouths[i]);
		float beside = abs(p.x * way.y - p.y * way.x);
		clear *= dot(p, way) > 0.0 ? smoothstep(26.0, 30.0, beside) : 1.0;
	}
	float half_wide = BUTTRESS_HALF * mix(1.25, 0.85, smoothstep(100.0, RIM_M, r));
	float brick = ruled(abs(off), half_wide, pixel) * smoothstep(101.0, 102.0, r) * clear;
	float course = at.y / 1.15;
	float bond = off / 2.3 + 0.5 * mod(floor(course), 2.0);
	vec3 bricks = mix(BRICK_DARK, BRICK, clamp(0.25 + 0.5 * broad + 0.6 * (world_grain(floor(vec2(bond, course)) + floor(bay) * 7.0) - 0.35), 0.0, 1.0));
	bricks = mix(bricks, JOINT, 0.7 * near * max(ruled(abs(fract(course + 0.5) - 0.5) * 1.15, 0.05, pixel), ruled(abs(fract(bond + 0.5) - 0.5) * 2.3, 0.05, pixel)));
	bricks *= mix(0.55, 1.0, smoothstep(0.0, 0.9, half_wide - abs(off)));
	vec3 brick_up = normalize(vec3(steep.x, 0.55, steep.y) + vec3(sideways.x, 0.0, sideways.y) * sign(off) * smoothstep(half_wide - 1.2, half_wide, abs(off)) * 1.2);
	wall = mix(wall, bricks, brick);
	wall_up = mix(wall_up, brick_up, brick);

	// --- which of them it is ---
	float is_wall = 1.0 - smoothstep(0.915, 0.955, up.y + 0.02 * (broad - 0.5));
	float to_end = length(p - end_room.xz);
	is_wall *= 1.0 - (1.0 - smoothstep(52.0, 62.0, to_end)) * (1.0 - smoothstep(end_room.y + 5.0, end_room.y + 9.0, at.y));
	vec3 look = mix(floor_look, wall, is_wall);
	bent = normalize(mix(up, wall_up, is_wall * 0.85));
	float land = smoothstep(LAND_Y, LAND_Y + 5.0, at.y + 4.0 * (broad - 0.5));
	look = mix(look, mix(LAVA, LAVA_PALE, broad * 0.7), land * (1.0 - brick));
	bent = normalize(mix(bent, up, land));

	// --- the bed of the great ball: its ring, the way in and the climb ---
	float along_z = abs(p.y);
	bool on_way = along_z > round_m + 9.0 && abs(p.x) < GROOVE_HALF_M && p.y < end_room.z + 9.0;
	Groove bed = groove(on_way ? vec2(p.x, p.y) : vec2(r - round_m, turn * round_m), at, pixel);
	float in_bed = bed.there * (on_way || abs(r - round_m) < GROOVE_HALF_M ? 1.0 : 0.0);
	look = mix(look, bed.albedo * bed_bright, in_bed);
	rough = mix(rough, 0.45 + 0.5 * bed.rough, in_bed);
	bent = normalize(mix(bent, up, in_bed));

	// --- the hearth: a kerb of brick laid flush, ash round it, and its smoke on the wall behind ---
	vec2 from_fire = abs(p - hearth.xy) - hearth.zw;
	float to_fire = max(from_fire.x, from_fire.y);
	float kerb = ruled(abs(to_fire - 2.0), 1.7, pixel);
	float round_it = from_fire.x > from_fire.y ? p.y : p.x;
	vec3 kerb_look = mix(BRICK, BRICK_DARK, world_grain(vec2(floor(round_it / 1.3), 5.0)));
	kerb_look = mix(kerb_look, JOINT, 0.7 * near * ruled(abs(fract(round_it / 1.3) - 0.5) * 1.3 - 0.58, 0.05, pixel));
	float ash = (1.0 - smoothstep(3.0, 13.0, to_fire + 7.0 * (broad - 0.5))) * smoothstep(-2.0, 1.0, to_fire);
	look = mix(look, SOOT * 2.4, ash * 0.75);
	look = mix(look, kerb_look, kerb);
	float plume_half = 5.0 + 0.10 * max(0.0, r - 90.0) + 7.0 * (world_patch(vec2(turn * 40.0, r * 0.10)) - 0.5);
	float plume = p.x < 0.0 ? (1.0 - smoothstep(plume_half * 0.35, plume_half, abs(p.y - hearth.y))) * smoothstep(94.0, 112.0, r) * (1.0 - land) : 0.0;
	look = mix(look, SOOT, plume * 0.88);

	// --- the basin: a white shore, and the run of the water that fills it ---
	vec2 from_water = p - basin.xy;
	float shore_m = 30.0 + 8.0 * (world_patch(p * 0.11 + 4.0) - 0.5) + 2.0 * (small - 0.5);
	float shore = (1.0 - smoothstep(shore_m - 5.0, shore_m, length(from_water))) * (1.0 - is_wall);
	float dried = 0.62 + 0.38 * world_patch(p * 0.6) - 0.16 * abs(sin(4.0 * (at.y - water_y) + broad * 3.0));
	look = mix(look, SALT * dried, shore * 0.86 * smoothstep(water_y - 0.5, water_y - 0.1, at.y));
	float beside_run = abs(p.y - basin.y + 1.6 * sin(p.x * 0.11) + 0.6 * sin(p.x * 0.31));
	float run_on = p.x > basin.x + 20.0 && p.x < RIM_M ? 1.0 : 0.0;
	float crusted = run_on * (1.0 - smoothstep(1.6, 4.6 + 3.0 * (broad - 0.5), beside_run));
	look = mix(look, SALT * (0.55 + 0.45 * small), crusted * 0.8);
	float wet = run_on * ruled(beside_run, 0.8, pixel);
	float falls = world_patch(vec2(beside_run * 2.2, r * 0.55 + TIME * 6.0 * motion)) * near + 0.5 * (1.0 - near);
	look = mix(look, mix(LAVA * 0.8, SALT * 1.1, smoothstep(0.35, 0.75, falls)), wet * 0.85);
	rough = mix(rough, 0.45, wet);
	bent = normalize(mix(bent, up, max(crusted, wet)));

	// --- the light behind a mouth that is open ---
	float morning = 0.0;
	float led = 0.0;
	for (int i = 0; i < 3; i++) {
		vec2 way = normalize(mouths[i]);
		float far = dot(p, way) - door_m;
		float beside = abs(p.x * way.y - p.y * way.x);
		float inside = (1.0 - smoothstep(10.0, 21.0, beside)) * smoothstep(-1.0, 2.0, far) * (1.0 - smoothstep(18.0, 62.0, far));
		float spilt = (1.0 - smoothstep(6.0, 13.0 - far * 0.30, beside)) * smoothstep(-46.0, 0.0, far) * (1.0 - step(0.0, far)) * 0.30;
		morning += lit[i] * (inside + spilt);
		led += way_lit[i] * ruled(abs(beside - WAY_HALF), 0.45, pixel) * smoothstep(-38.0, -36.0, far) * (1.0 - smoothstep(-1.0, 0.0, far)) * step(0.0, dot(p, way));
	}

	ALBEDO = look;
	float faced = 0.25 + 0.75 * max(0.0, dot(bent, MORNING_FROM));
	EMISSION = LIT * led + MORNING * look * faced * dawn * 0.9 + MORNING * morning * (0.55 + 1.2 * look) + LIT * in_bed * bed.strip * ring_lit * (on_way ? 0.0 : 1.0);
	METALLIC = bed.metal * in_bed;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(bent, 0.0)).xyz);
}
