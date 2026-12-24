shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

// Water that bursts up through a floor. UV.x runs once round it. `part` 0 is the column, UV.y 0 at its foot and 1 at its
// top; 1 the skirt that runs out from it, UV.y 0 at the column and 1 at its lip; 2 the floor it leaves wet, UV.y 0 in the
// middle and 1 at the rim.
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/water_body.gdshaderinc"

uniform int part = 0;
// Seconds since it broke through.
uniform float age = 0.0;
uniform float radius_m = 7.0;
uniform float high_m = 10.5;
uniform float luck = 0.0;
// 0 holds its folds still under reduced motion.
uniform float runs = 1.0;
// How pale its foam may get, less under the flash guard.
uniform float pale = 1.0;
uniform float dries_s = 6.0;

const float COLUMN_M = 1.75;
const float SKIRT_HIGH_M = 1.5;
const float RISE_S = 0.05;
const float RUNS_OUT_S = 0.06;
// It stands this long, then it falls.
const float STANDS_S = 0.30;
const float GRAVITY = 22.0;
const float JET_MPS = 16.0;

varying vec3 side;
varying float along_m;

void vertex() {
	float turn = UV.x * TAU;
	vec3 out_of = vec3(cos(turn), 0.0, sin(turn));
	side = normalize(mat3(VIEW_MATRIX) * vec3(-sin(turn), 0.0, cos(turn)));
	float clock = age * runs;
	if (part == 0) {
		float late = max(age - STANDS_S, 0.0);
		along_m = UV.y * high_m * (1.0 - exp(-age / RISE_S));
		float lump = water_lift(vec2(UV.x * 16.0, along_m * 1.3 - clock * JET_MPS + luck * 9.0), 2.0, 2.0);
		float tongue = water_lift(vec2(UV.x * 32.0, luck * 7.0 + 3.0), 4.0, 2.0);
		float wide = mix(COLUMN_M, COLUMN_M * 0.7, smoothstep(0.0, 0.35, UV.y)) + UV.y * UV.y * UV.y * (0.4 + 1.7 * age);
		VERTEX = out_of * (wide + lump * (0.7 + UV.y)) + vec3(0.0, along_m + tongue * 3.0 * UV.y - 0.5 * GRAVITY * late * late, 0.0);
		NORMAL = normalize(out_of + vec3(0.0, 0.2, 0.0));
	} else if (part == 1) {
		float tongue = water_lift(vec2(UV.x * 32.0, luck * 5.0), 4.0, 2.0) + water_lift(vec2(UV.x * 40.0, luck * 3.0 + UV.y * 2.0), 1.0, 1.0) * 2.0;
		float front = radius_m * (1.0 - exp(-age / RUNS_OUT_S));
		along_m = front * mix(0.15, 1.0, UV.y);
		float lip = smoothstep(0.0, 0.85, UV.y) * (1.0 - 0.7 * smoothstep(0.9, 1.0, UV.y));
		VERTEX = out_of * (along_m + tongue * 2.6 * UV.y) + vec3(0.0, SKIRT_HIGH_M * exp(-age / 0.30) * lip * max(0.55 + tongue * 1.8, 0.05) + 0.06, 0.0);
		NORMAL = normalize(out_of * 0.6 + vec3(0.0, 1.0, 0.0));
	} else {
		along_m = radius_m * UV.y;
		VERTEX = out_of * along_m + vec3(0.0, 0.04, 0.0);
		NORMAL = vec3(0.0, 1.0, 0.0);
	}
}

void fragment() {
	float shown = chase_coverage(VERTEX, VIEW_MATRIX) * water_near(VERTEX);
	if (part == 2) {
		float blot = texture(water_foam, vec2(cos(UV.x * TAU), sin(UV.x * TAU)) * UV.y * 0.9 + luck).r;
		float wet = smoothstep(0.04, 0.25, age) * (1.0 - smoothstep(dries_s * 0.35, dries_s, age + blot * dries_s * 0.4));
		// A wet floor is a darker floor. A strong gloss would turn it into a pale plate.
		ALBEDO = FLOOD_DEEP * 0.35;
		ROUGHNESS = 0.32;
		SPECULAR = 0.25;
		ALPHA = 0.74 * wet * smoothstep(0.0, 0.10, 1.0 - UV.y - (0.30 * blot)) * shown;
	} else {
		float clock = age * runs;
		vec2 at = vec2((along_m - clock * JET_MPS * (part == 0 ? 1.0 : 0.3)) / 7.0 + luck, UV.x * (part == 0 ? 3.0 : 6.0));
		vec3 fold = water_wave(vec2(at.x * 7.0, UV.x * 8.0), 1.0);
		float lace = texture(water_foam, at + fold.xy * 0.02).r;
		float strings = texture(water_foam, at * vec2(0.6, 1.0) + 0.37).b;
		float froth = texture(water_foam, at * vec2(2.0, 2.0) + 0.11).g;
		float web = smoothstep(0.08, 0.92, mix(lace, strings, 0.4));
		// The top tears first, then all of it opens into drops.
		float gone = part == 0 ? smoothstep(0.35, 1.05, age + 0.3 * (UV.y - 0.5)) : smoothstep(0.10, 0.62, age);
		float holds = 1.12 - 1.2 * gone - (part == 0 ? 0.5 : 0.85) * smoothstep(0.5, 1.0, UV.y);
		float thin = max(gone, smoothstep(0.55, 1.0, UV.y));
		float sheet = water_white(web, clamp(holds, 0.0, 1.0), 0.18);
		float white = water_white(web, mix(0.16, 0.62, thin), 0.5) * mix(0.7, 1.0, froth) * pale;
		NORMAL = normalize(NORMAL + (side * fold.y + VIEW_MATRIX[1].xyz * fold.x) * 0.8);
		vec3 silt = mix(FLOOD_DEEP, FLOOD_LIT, smoothstep(-0.05, 0.08, fold.z) * 0.7 + 0.3 * thin);
		ALBEDO = mix(silt, mix(SCUM, CREAM, smoothstep(0.35, 0.9, white)) * mix(0.8, 1.05, froth), white);
		BACKLIGHT = ALBEDO * 0.3;
		ROUGHNESS = mix(0.2, 0.85, white);
		SPECULAR = mix(0.4, 0.25, white);
		ALPHA = sheet * shown;
	}
}
