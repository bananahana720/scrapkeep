shader_type spatial;
render_mode cull_disabled, depth_draw_always;

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/water_body.gdshaderinc"

// Water off a broken edge. UV is [-1 to 1 across, metres fallen], UV2.x how high over the floor that part leaves it.
// A thin flow only leaves from the bottom of the trough. It speeds up as it falls, so its foam is pulled into threads
// and the sheet opens into them.
uniform float flow = 0.0;
uniform float bank_m = 4.6;
uniform float fade_m = 26.0;
uniform float half_m = 6.0;
// 1 the mud of the flood, 0 the olive of a clear river.
uniform float stirred = 1.0;
const float LEAVES_MPS = 5.0;
const float GRAVITY = 9.81;

void fragment() {
	float shown = chase_coverage(VERTEX, VIEW_MATRIX);
	float inside = 1.0 - smoothstep(bank_m * flow * 0.7, bank_m * flow + 0.05, UV2.x);
	float fell_s = (sqrt(LEAVES_MPS * LEAVES_MPS + 2.0 * GRAVITY * UV.y) - LEAVES_MPS) / GRAVITY;
	vec2 at = vec2((fell_s - TIME) * LEAVES_MPS, UV.x * half_m);
	vec3 folds = water_wave(at * vec2(0.30, 1.3), 1.4);
	vec2 bent = at + folds.xy * 0.12;
	float strings = texture(water_foam, bent / (FOAM_M * vec2(5.0, 1.0))).b;
	float lace = texture(water_foam, bent / (FOAM_M * vec2(2.6, 0.6)) + 0.31).r;
	float froth = texture(water_foam, at / (FOAM_M * vec2(0.9, 0.55))).g;
	float web = smoothstep(0.08, 0.92, mix(strings, lace, 0.35));

	float open = smoothstep(0.0, fade_m, UV.y);
	float holds = inside * mix(mix(0.72, 1.05, flow), 0.42, open);
	float sheet = water_white(web, holds, 0.35);
	float white = water_white(web, mix(0.52, 0.95, open), 0.4) * mix(0.75, 1.0, froth);
	// The rider goes through it: right before the eye it is only a glimpse.
	float a = sheet * mix(0.62, 0.92, white) * smoothstep(3.0, 14.0, -VERTEX.z) * shown;
	if (flow < 0.02 || a < 0.02) {
		discard;
	}
	NORMAL = normalize(NORMAL + (vec3(folds.y, folds.x, 0.0) + vec3(froth - 0.5, 0.0, 0.0)) * 0.8);
	vec3 foam = CREAM * mix(0.7, 1.0, froth);
	// It is torn full of air on its way down and gets lighter.
	vec3 clear = mix(OLIVE * 2.0, FLOOD_LIT * mix(1.2, 2.2, open), stirred);
	ALBEDO = mix(clear, foam, white);
	// Light comes through falling water from behind.
	BACKLIGHT = mix(clear * 2.2, foam, white) * 0.7;
	ROUGHNESS = mix(0.10, 0.7, white);
	ALPHA = a;
}
