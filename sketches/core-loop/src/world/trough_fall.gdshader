shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Water off a broken edge. UV is [-1 to 1 across, metres fallen], UV2.x how high over the floor that part leaves it.
// A thin flow only leaves from the bottom of the trough and falls in threads.
uniform float flow = 0.0;
uniform float bank_m = 4.6;
uniform float fade_m = 26.0;
uniform vec3 deep : source_color = vec3(0.12, 0.35, 0.39);
uniform vec3 bright : source_color = vec3(0.33, 0.62, 0.61);
uniform vec3 foam : source_color = vec3(0.90, 0.94, 0.92);

void fragment() {
	float down = UV.y - TIME * 13.0;
	float thread = sin(UV.x * 31.0 + sin(down * 0.31) * 0.9) * 0.5 + 0.5;
	float clump = sin(down * 0.9 + sin(UV.x * 9.0) * 2.2) * 0.5 + 0.5;
	float body = mix(thread * 0.75 + clump * 0.35, 1.0, flow * flow * 0.3);
	float inside = 1.0 - smoothstep(bank_m * flow * 0.75, bank_m * flow + 0.05, UV2.x);
	float torn = 1.0 - smoothstep(0.0, fade_m, UV.y) * 0.8;
	float a = inside * torn * smoothstep(0.35, 0.8, body);
	if (flow < 0.02 || a < 0.03 || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float white = smoothstep(0.62, 0.78, thread * 0.45 + clump * 0.45 + UV.y / fade_m * 0.5);
	ALBEDO = mix(mix(deep, bright, clump), foam, white);
	ROUGHNESS = 0.35;
	// The rider goes through it: right before the eye it is only a glimpse.
	ALPHA = a * mix(0.55, 0.85, white) * smoothstep(3.0, 14.0, -VERTEX.z);
}
