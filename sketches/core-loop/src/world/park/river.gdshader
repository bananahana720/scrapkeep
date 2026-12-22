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

varying vec2 at_m;
varying vec2 bank;
varying mat3 frame;

void vertex() {
	at_m = UV;
	bank = UV2;
	vec2 run = at_m - vec2(TIME * motion * flow_mps, 0.0);
	float deep = smoothstep(0.1, 1.2, bank.x);
	VERTEX += NORMAL * (water_lift(run * vec2(0.8, 1.0), 4.0, 3.0) * 1.4 + 0.22 * sin(at_m.x * 0.62 + 1.4 * sin(at_m.y * 0.21))) * deep;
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
	float phase = at_m.x * 0.62 + 1.4 * sin(at_m.y * 0.21);
	float steep = smoothstep(0.02, 0.5, 1.0 - abs(dot(frame[2], VIEW_MATRIX[1].xyz)));
	float drift = texture(water_waves, run / vec2(61.0, 27.0)).b;
	WaterRun w;
	w.at = at_m;
	w.travel = t * flow_mps;
	w.stretch = mix(1.8, 3.0, steep);
	w.lean = (swell.xy * 1.4 + vec2(0.22 * 0.62 * cos(phase), 0.0)) * smoothstep(0.1, 1.2, bank.x);
	w.chop = 1.0;
	w.cover = mix(0.06, 0.45, smoothstep(0.38, 0.7, drift)) + 0.22 * smoothstep(0.3, 1.0, sin(phase));
	w.cover += 0.5 * (1.0 - smoothstep(0.0, 2.2, bank.y + (drift - 0.5) * 3.0)) + 0.5 * steep;
	w.cover = mix(w.cover, 0.95, 1.0 - smoothstep(2.0, 40.0, back));
	w.stirred = 0.25 + 0.6 * (1.0 - smoothstep(4.0, 70.0, back));
	w.swallows = 1.1;
	w.pixel = max(length(dFdx(at_m)), length(dFdy(at_m)));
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
	ALPHA = fray * mix(1.0, f.white * 0.6, pool) * smoothstep(0.0, 1.5, back) * shown;
}
