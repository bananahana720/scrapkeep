shader_type spatial;
render_mode cull_disabled, depth_draw_always;

// The river a park is left on. UV is metres along the current from the gate and metres across, UV2 the depth of the
// bed under this point and the metres to the nearer bank.
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#define WATER_SEES
#include "res://assets/shaders/water_body.gdshaderinc"

uniform float motion = 1.0;
uniform float front = 0.0;
uniform float roll_over = 1e6;
uniform float flow_mps = 16.0;
uniform float keep_center = 0.0;
// Where water falls into it: metres downstream, metres across, and how far its foam boils round there.
uniform vec3 lands = vec3(-1e4, 0.0, 1.0);

const float STANDING_M = 10.0;
const float STANDING_HIGH_M = 0.30;

varying vec2 at_m;
varying vec2 bank;
varying mat3 frame;

void vertex() {
	at_m = UV;
	bank = UV2;
	vec2 run = at_m - vec2(TIME * motion * flow_mps, 0.0);
	float deep = smoothstep(0.1, 1.2, bank.x);
	VERTEX += NORMAL * (water_lift(run * vec2(0.8, 1.0), 4.0, 3.0) * 1.4 + water_standing(at_m, STANDING_M, STANDING_HIGH_M).x) * deep;
	mat3 to_view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
	frame = mat3(normalize(to_view * TANGENT), normalize(to_view * BINORMAL), normalize(to_view * NORMAL));
}

void fragment() {
	float shown = mix(chase_coverage(VERTEX, VIEW_MATRIX), 1.0, keep_center);
	float t = TIME * motion;
	vec2 run = at_m - vec2(t * flow_mps, 0.0);
	float back = front - abs(at_m.x) + (texture(water_foam, vec2(at_m.y / 11.0, t * 0.17)).r - 0.5) * 7.0;
	if (back < 0.0 || shown <= 0.0) {
		discard;
	}
	vec3 swell = water_wave(run * vec2(0.8, 1.0), 4.0);
	vec2 stands = water_standing(at_m, STANDING_M, STANDING_HIGH_M);
	float level = abs(dot(frame[2], VIEW_MATRIX[1].xyz));
	float steep = smoothstep(0.13, 0.42, sqrt(max(1.0 - level * level, 0.0)));
	float drift = texture(water_waves, run / vec2(61.0, 27.0)).b;
	WaterRun w = water_run(at_m, t * flow_mps, 2.2);
	w.lean = (swell.xy * 1.4 + vec2(stands.y, 0.0)) * smoothstep(0.1, 1.2, bank.x);
	w.cover = 0.06 * smoothstep(0.5, 0.75, drift) + steep * (0.45 + 0.35 * smoothstep(0.05, 0.38, stands.x));
	w.cover += 0.22 * (1.0 - smoothstep(0.0, 1.2, bank.y + (drift - 0.5) * 2.0));
	w.cover += 0.8 * (1.0 - smoothstep(0.1, 1.0, max(at_m.x - lands.x, 0.0) / lands.z + (drift - 0.5) * 0.8));
	w.cover = mix(w.cover, 0.95, 1.0 - smoothstep(2.0, 24.0, back));
	w.silt = OLIVE;
	w.swallows = 1.3;
	w.crest = smoothstep(-0.25, 0.45, swell.z + stands.x);
	WaterFace f = water_face(w, frame, VERTEX, VIEW, SCREEN_UV, FRAGCOORD.xy, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	ALBEDO = f.albedo;
	EMISSION = f.emission;
	NORMAL = f.normal;
	RADIANCE = f.mirror;
	ROUGHNESS = f.rough;
	SPECULAR = f.specular;
	BACKLIGHT = f.back;
	// The race fans out into the reservoir and leaves a broken ribbon of foam.
	float pool = smoothstep(roll_over, roll_over + 30.0, at_m.x);
	float fray = smoothstep(0.0, 0.5, bank.y + (f.web - 0.5) * 1.4) * smoothstep(-0.02, 0.08, bank.x);
	ALPHA = fray * mix(1.0, f.white * 0.6, pool) * smoothstep(0.0, 1.5, back) * shown * water_near(VERTEX);
}
