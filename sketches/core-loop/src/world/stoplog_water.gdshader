shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// The flood sheet of stoplogs.gd. VERTEX is the floor point, UV [metres along the flow, -1 to 1 across].
// The depth curve is StoplogFlood.depth_behind; tests/stoplogs_test.gd holds the two together.
uniform float front_m = -1.0;
uniform float run_m = 300.0;
uniform float body_m = 80.0;
uniform float crest_m = 1.1;
uniform float body_deep_m = 0.7;
uniform float rise_m = 4.0;
uniform float fade_m = 30.0;
uniform float half_m = 20.0;
uniform vec3 silt : source_color = vec3(0.46, 0.28, 0.16);
uniform vec3 foam : source_color = vec3(0.78, 0.70, 0.60);

varying float back_m;
varying float deep_m;

float depth_behind(float back) {
	if (back <= 0.0 || back >= body_m) {
		return 0.0;
	}
	float crest = crest_m * smoothstep(0.0, rise_m, back);
	return mix(crest, body_deep_m, smoothstep(rise_m, 24.0, back)) * (1.0 - smoothstep(body_m - 40.0, body_m, back));
}

void vertex() {
	back_m = front_m - UV.x;
	deep_m = depth_behind(back_m) * (1.0 - smoothstep(run_m - fade_m, run_m, UV.x)) * (1.0 - pow(UV.y, 4.0));
	float chop = sin(UV.x * 0.8 - TIME * 9.0 + UV.y * 4.0) * 0.10 + sin(UV.x * 0.31 - TIME * 5.0 - UV.y * 7.0) * 0.12;
	VERTEX.y += deep_m * (1.0 + chop) - 0.10;
}

void fragment() {
	if (back_m < 0.0 || deep_m < 0.04 || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float along = UV.x - TIME * 13.0;
	float streak = smoothstep(0.55, 0.98, sin(UV.y * half_m * 1.3 + sin(along * 0.21) * 2.0) * 0.5 + 0.5 + sin(along * 0.7) * 0.14);
	float white = clamp(1.0 - back_m / 7.0 + streak * 0.35 + (1.0 - smoothstep(0.05, 0.35, deep_m)) * 0.5, 0.0, 1.0);
	ALBEDO = mix(silt, foam, white);
	ROUGHNESS = 0.35;
	SPECULAR = 0.25;
	ALPHA = mix(0.78, 0.95, white);
}
