shader_type spatial;
render_mode cull_disabled, depth_draw_always;

// Water with a level: pools, ponds, channels, a flooded floor. It finds its own shore, wherever something solid comes
// up through it, so any flat sheet that reaches into the banks will do.
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#define WATER_SEES
#include "res://assets/shaders/water_body.gdshaderinc"
global uniform float water_flow_scale;

// Metres a second it runs east and south, how rough it is, how much of it is white, and how fast it hides its bed.
uniform vec2 flow = vec2(0.25, 0.1);
uniform float choppy : hint_range(0.0, 1.5) = 0.35;
uniform float foam_share : hint_range(0.0, 1.0) = 0.04;
uniform float stirred : hint_range(0.0, 1.0) = 0.1;
uniform float swallows = 0.7;
// 0 a river's silt, 1 the dark green of water that has stood behind a dam.
uniform float still : hint_range(0.0, 1.0) = 0.0;
// Metres of foam and lapping along its shore.
uniform float shore_m = 0.35;
// Centre and half size of the rectangle it fills, and its turn in radians. It frays there where no bank holds it.
uniform vec4 basin = vec4(0.0);
uniform float basin_turn = 0.0;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float shown = chase_coverage(VERTEX, VIEW_MATRIX);
	if (shown <= 0.0) {
		discard;
	}
	float speed = max(length(flow), 0.001);
	vec2 way = flow / speed;
	vec3 along = mat3(VIEW_MATRIX) * vec3(way.x, 0.0, way.y);
	vec3 side = mat3(VIEW_MATRIX) * vec3(-way.y, 0.0, way.x);
	vec3 up = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	float t = TIME * water_flow_scale;
	WaterRun w = water_run(vec2(dot(place.xz, way), dot(place.xz, vec2(-way.y, way.x))), t * speed, 1.0 + 0.12 * min(speed, 14.0));
	// Two trains of small waves cross, so slow water never slides like a cloth. Gusts roughen it in places.
	float gust = smoothstep(0.35, 0.7, texture(water_waves, (w.at - vec2(t * 1.3, t * 0.4)) / vec2(83.0, 57.0)).b);
	vec2 cross_ = water_wave(w.at.yx * vec2(1.0, -1.0) + vec2(t * 0.55, t * 0.21), 0.9).yx;
	vec3 swell = water_wave(w.at - vec2(t * (0.8 + speed), 0.0), 4.0);
	w.chop = choppy * mix(0.35, 1.0, gust);
	w.lean = (swell.xy * 0.35 + cross_ * 0.55) * w.chop;
	float gap = water_gap(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX);
	float deep = max(gap, 0.0) * abs(dot(VIEW, up));
	float lap = deep + swell.z * 0.25;
	float drift = texture(water_waves, (w.at - vec2(w.travel, 0.0)) / vec2(47.0, 21.0)).b;
	w.cover = foam_share * smoothstep(0.35, 0.65, drift) * 1.8 + 0.55 * (1.0 - smoothstep(0.0, shore_m, lap)) * smoothstep(0.02, 0.8, speed + choppy);
	float inside = 1e3;
	if (basin.z > 0.0) {
		vec2 q = place.xz - basin.xy;
		q = vec2(q.x * cos(basin_turn) - q.y * sin(basin_turn), q.x * sin(basin_turn) + q.y * cos(basin_turn));
		vec2 to_edge = basin.zw - abs(q);
		inside = min(to_edge.x, to_edge.y) - 3.0 * texture(water_foam, place.xz / 13.0).r;
	}
	w.cover += 0.5 * (1.0 - smoothstep(0.0, 2.0, inside));
	w.silt = mix(SILT, STILL, still);
	w.stirred = stirred;
	w.crest = smoothstep(-0.2, 0.35, swell.z);
	w.gloss = 1.0 - 0.45 * stirred;
	w.swallows = swallows;
	WaterFace f = water_face(w, mat3(along, side, up), VERTEX, VIEW, SCREEN_UV, FRAGCOORD.xy, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	ALBEDO = f.albedo;
	EMISSION = f.emission;
	NORMAL = f.normal;
	RADIANCE = f.mirror;
	ROUGHNESS = f.rough;
	SPECULAR = f.specular;
	BACKLIGHT = f.back;
	ALPHA = smoothstep(0.0, 0.03, deep) * smoothstep(0.0, 0.7, inside) * shown * water_near(VERTEX);
}
