shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// VERTEX is the floor point, NORMAL the way across, UV [metres along, -1 to 1 across], UV2.x how far up the outside wall
// of the bend the fast water leans. The crest climbs to there, and a thin tongue runs ahead of it where the push is strongest.
// The depth curve is TroughRide.depth_behind; tests/trough_ride_test.gd holds the two together.
uniform float front_m = -1.0;
uniform float body_m = 150.0;
uniform float crest_deep_m = 4.6;
uniform float body_deep_m = 2.6;
uniform float radius_m = 7.0;
uniform float flat_m = 2.0;
uniform float wide_half_m = 0.0;
uniform float wide_until_m = 0.0;
// Between these two there is no floor: the water breaks up and falls white.
uniform vec2 gap_m = vec2(-1.0, -1.0);
uniform vec3 deep : source_color = vec3(0.16, 0.36, 0.36);
uniform vec3 foam : source_color = vec3(0.86, 0.90, 0.88);

const float FILM_HALF_M = 3.2;
const float FILM_M = 0.22;
uniform float tongue_m = 14.0;

varying float back_m;
varying vec2 flow;
varying float loose;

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
	float half_m = max(max(held, wide_half_m * wide), FILM_HALF_M * film * smoothstep(-tongue_m, -tongue_m * 0.4, back_m));
	float chop = sin(UV.x * 0.9 + TIME * 7.0 + UV.y * 3.0) * 0.18 + sin(UV.x * 0.37 - TIME * 5.0 - UV.y * 5.0) * 0.22;
	float edge = 1.0 - UV.y * UV.y * 0.35;
	float across = UV.y * half_m;
	float bowl = radius_m - sqrt(max(radius_m * radius_m - across * across, 0.0));
	float up = max(deep_m * edge + chop * step(0.4, deep_m) - 0.12, (bowl + FILM_M) * film);
	float lean = UV2.x * (1.0 - wide) * mix(1.0, 0.2, smoothstep(8.0, 40.0, back_m));
	vec2 off = vec2(across, up - radius_m);
	off = vec2(off.x * cos(lean) - off.y * sin(lean), off.x * sin(lean) + off.y * cos(lean));
	VERTEX += side * (off.x + sin(lean) * flat_m * 0.5) + vec3(0.0, off.y + radius_m, 0.0);
	NORMAL = normalize(vec3(-cos(UV.x * 0.9 + TIME * 7.0) * 0.18, 1.0, -cos(UV.x * 0.37 - TIME * 5.0) * 0.14));
	loose = smoothstep(gap_m.x - 2.0, gap_m.x + 3.0, UV.x) * (1.0 - smoothstep(gap_m.y, gap_m.y + 6.0, UV.x));
	flow = vec2(UV.x - TIME * 24.0, UV.y * half_m);
}

void fragment() {
	if (back_m < -tongue_m || back_m > body_m || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float streak = smoothstep(0.62, 0.95, sin(flow.y * 2.1 + sin(flow.x * 0.23) * 2.0) * 0.5 + 0.5 + sin(flow.x * 0.8) * 0.12);
	float white = clamp(1.0 - abs(back_m) / 9.0, 0.25 * step(back_m, 0.0), 1.0) + streak * 0.35 + loose * 0.7;
	ALBEDO = mix(deep, foam, clamp(white, 0.0, 1.0));
	ROUGHNESS = 0.2;
	float threads = sin(flow.y * 3.7 + sin(flow.x * 0.4)) * 0.5 + 0.5 + sin(flow.x * 1.1) * 0.25;
	ALPHA = mix(0.80, 0.96, clamp(white, 0.0, 1.0)) * mix(1.0, smoothstep(0.35, 0.75, threads), loose);
}
