shader_type spatial;
render_mode cull_disabled, depth_draw_never;

// Water that bursts up through a floor. UV.x runs once round it. `part` 0 is the column, UV.y 0 at its foot and 1 at its
// top; 1 the skirt that runs out from it, UV.y 0 at the column and 1 at its lip.
#define WATER_PLAIN
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/water_body.gdshaderinc"
#include "res://src/world/water_burst_ground.gdshaderinc"

uniform int part = 0;
// Seconds since it broke through.
uniform float age = 0.0;
uniform float radius_m = 5.0;
uniform float high_m = 7.5;
uniform float luck = 0.0;
// 0 holds its folds still under reduced motion.
uniform float runs = 1.0;
// How pale its foam may get, less under the flash guard.
uniform float pale = 1.0;

const float COLUMN_M = 0.8;
const float SKIRT_HIGH_M = 2.5;
const float RISE_S = 0.05;
const float RUNS_OUT_S = 0.06;
// It stands this long, then it falls.
const float STANDS_S = 0.22;
const float GRAVITY = 22.0;
const float JET_MPS = 16.0;
// Water full of red mud: dark and wet in its depth, tan where air is beaten into it.
// Both are far from the dry sand it stands on, or it would look like something that grows there.
const vec3 MUD_DEEP = vec3(0.042, 0.022, 0.012);
const vec3 MUD_LIT = vec3(0.125, 0.070, 0.038);
const vec3 MUD_FOAM = vec3(0.600, 0.490, 0.375);

varying vec3 side;
varying float along_m;

void vertex() {
	float turn = UV.x * TAU;
	vec3 out_of = vec3(cos(turn), 0.0, sin(turn));
	side = normalize(mat3(VIEW_MATRIX) * vec3(-sin(turn), 0.0, cos(turn)));
	float clock = age * runs;
	if (part == 0) {
		// It is thrown up in tongues. Each has its own height and leans out its own way, so it opens like a torn crown.
		float late = max(age - STANDS_S, 0.0);
		float tongue = clamp(water_lift(vec2(UV.x * 32.0, luck * 7.0 + 3.0), 4.0, 1.0) * 3.2, -0.6, 0.6);
		float split = clamp(water_lift(vec2(UV.x * 48.0, luck * 5.0 + 1.0), 2.0, 1.0) * 5.0, -0.6, 0.6);
		along_m = UV.y * high_m * (1.0 - exp(-age / RISE_S)) * (0.86 + 0.24 * tongue + 0.26 * split * UV.y);
		float lump = water_lift(vec2(UV.x * 16.0, along_m * 1.3 - clock * JET_MPS + luck * 9.0), 2.0, 1.0);
		// It widens from the hole on, like everything that is thrown. A waist would make a tree of it.
		float open_m = UV.y * (1.5 + 3.4 * age) * (1.0 + 0.6 * split * UV.y - 0.4 * tongue);
		float wide = COLUMN_M + open_m;
		VERTEX = out_of * (wide + lump * (1.1 + UV.y)) + vec3(0.0, along_m - 0.5 * GRAVITY * late * late, 0.0);
		NORMAL = normalize(out_of + vec3(0.0, 0.2 - 0.6 * UV.y, 0.0));
	} else {
		float tongue = water_lift(vec2(UV.x * 32.0, luck * 5.0), 4.0, 2.0) + water_lift(vec2(UV.x * 40.0, luck * 3.0 + UV.y * 2.0), 1.0, 1.0) * 2.0;
		float front = radius_m * (1.0 - exp(-age / RUNS_OUT_S));
		along_m = front * mix(0.15, 1.0, UV.y);
		float lip = smoothstep(0.0, 0.85, UV.y) * (1.0 - 0.7 * smoothstep(0.9, 1.0, UV.y));
		VERTEX = out_of * (along_m + tongue * 2.6 * UV.y) + vec3(0.0, SKIRT_HIGH_M * exp(-age / 0.30) * lip * max(0.55 + tongue * 1.8, 0.05) + 0.08 + ground_at(UV.x, along_m / radius_m), 0.0);
		NORMAL = normalize(out_of * 0.6 + vec3(0.0, 1.0, 0.0));
	}
}

void fragment() {
	bool column = part == 0;
	float clock = age * runs;
	// Foam in long soft strings that fly with the water.
	vec2 at = vec2((along_m - clock * JET_MPS) / 9.0 + luck, UV.x * 2.0);
	if (!column) {
		// Laid out flat, so the skirt tears into rags and not into spokes.
		at = vec2(cos(UV.x * TAU), sin(UV.x * TAU)) * (along_m - clock * 5.0) / 4.0 + luck;
	}
	vec3 fold = water_wave(vec2(at.x * 4.0, UV.x * 8.0), 1.6);
	float lace = texture(water_foam, at + fold.xy * 0.02).r;
	float strings = texture(water_foam, at * vec2(column ? 0.5 : 0.8, column ? 1.0 : 0.8) + 0.37).b;
	float web = smoothstep(0.08, 0.92, mix(lace, strings, 0.55));
	// The top tears first, then all of it opens into drops.
	float gone = column ? smoothstep(0.22, 0.75, age + 0.3 * (UV.y - 0.5)) : smoothstep(0.10, 0.55, age);
	float up = smoothstep(column ? 0.25 : 0.35, 1.0, UV.y);
	float thin = max(gone, up);
	// A jet is round: towards its outline one looks through less and less water.
	float round_off = column ? smoothstep(0.08, 0.62, abs(dot(normalize(NORMAL), VIEW))) : 1.0;
	float holds = (1.15 - 1.25 * gone - (column ? 0.50 : 0.80) * up) * mix(0.45, 1.0, round_off);
	// Its rim is all shreds, never the straight edge of the mesh.
	holds -= smoothstep(0.70, 0.98, UV.y) * 0.75;
	float sheet = water_white(web, clamp(holds, 0.0, 1.0), 0.42);
	float white = water_white(web, mix(0.10, 0.50, thin), 0.62) * pale;

	NORMAL = normalize(NORMAL + (side * fold.y + VIEW_MATRIX[1].xyz * fold.x) * 0.5);
	vec3 mud = mix(MUD_DEEP, MUD_LIT, clamp(0.30 + 0.25 * web + 0.55 * thin, 0.0, 1.0));
	ALBEDO = mix(mud, MUD_FOAM, white);
	// Thrown water lets the light in.
	BACKLIGHT = ALBEDO * 0.25;
	// It is broken up too finely to mirror a whole blue sky, which would turn the brown grey.
	ROUGHNESS = mix(0.26, 0.9, white);
	SPECULAR = mix(column ? 0.45 : 0.20, 0.05, white);
	ALPHA = sheet * mix(0.72, 0.96, round_off) * chase_coverage(VERTEX, VIEW_MATRIX) * water_near(VERTEX);
}
