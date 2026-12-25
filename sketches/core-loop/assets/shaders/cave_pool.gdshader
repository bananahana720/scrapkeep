shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;

// A film of dark water over the floor of a cave. The mesh lies on the ground itself (src/combat/caisson_pool.gd), so
// what is painted on the floor stays over the water and no lens ever gets under it. The water is wherever `water_m` stands
// over the ground: a low level leaves puddles, and the shore breaks where the floor rises.
#include "res://assets/shaders/world_surface.gdshaderinc"
#define WATER_SEES
#include "res://assets/shaders/water_body.gdshaderinc"
global uniform float water_flow_scale;

// Metres over the middle of the floor. Everything here is in the mesh's own space.
uniform float water_m = 0.9;
// Something stands in the middle this many metres wide to each side, and the water stands round it.
uniform float island_m = 8.6;
// Two shafts of daylight that stand near it: from where and which way each falls, and how wide it is.
uniform vec4 beam_from[2];
uniform vec3 beam_way[2];
uniform vec3 beam_colour : source_color = vec3(1.0, 0.93, 0.80);
// The rock of the cave in the mirror, low by the floor and high up.
uniform vec3 wall_low : source_color = vec3(0.23, 0.17, 0.13);
uniform vec3 wall_high : source_color = vec3(0.10, 0.08, 0.075);

const float PULL = 0.004;

varying vec3 place;
varying vec2 on_map;

// Metres of water over the ground. caisson_pool.gd works out the same number for the ball.
float cave_depth(vec3 p) {
	return water_m - p.y + 0.90 * (world_patch(p.xz * 0.13 + 3.7) - 0.5) + 0.34 * (world_patch(p.xz * 0.47 + 8.1) - 0.5)
			+ 0.10 * (world_patch(p.xz * 1.9) - 0.5);
}

void vertex() {
	place = VERTEX;
	on_map = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	// The ground is drawn coarser far off, so the film is drawn a little nearer the eye than it lies.
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz * (1.0 - PULL), 1.0);
}

void fragment() {
	float pixel = max(length(dFdx(place.xz)), length(dFdy(place.xz)));
	float depth = cave_depth(place);
	float out_m = length(place.xz) - island_m;
	depth = min(depth, out_m * 0.8 + 0.12 * (world_patch(place.xz * 0.9 + 2.0) - 0.5));
	// The rock is soaked for a stride beyond the water.
	float wet = smoothstep(-0.34, -0.04, depth);
	if (wet <= 0.0) {
		discard;
	}
	float water = smoothstep(0.0, 0.03 + pixel * 0.06, depth);
	float deep = 1.0 - exp(-max(depth, 0.0) * 7.0);

	float t = TIME * water_flow_scale;
	vec3 swell = water_wave(place.xz + vec2(t * 0.21, t * 0.13), 0.7);
	vec3 cross_ = water_wave(place.zx * vec2(1.0, -1.0) + vec2(t * 0.17, -t * 0.1), 0.31);
	vec3 rings = mine_pool_rings(on_map, pixel);
	vec2 lean = (swell.xy * 0.030 + cross_.xy * 0.020) / (1.0 + pixel * 6.0) + rings.xy;
	vec3 up = normalize(vec3(-lean.x, 1.0, -lean.y));
	vec3 eye = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
	vec3 ray = reflect(-eye, up);
	ray.y = max(ray.y, 0.02);
	float facing = clamp(dot(eye, up), 0.0, 1.0);

	// The mirror: the picture where the screen holds it, else the dark rock, and the daylight in the air over both.
	vec3 mirror = mix(wall_low, wall_high, smoothstep(0.05, 0.7, ray.y));
	if (water > 0.0) {
		float dither = fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.00584))));
		vec4 hit = water_mirror(VERTEX, normalize(mat3(VIEW_MATRIX) * ray), PROJECTION_MATRIX, dither);
		mirror = mix(mirror, hit.rgb, hit.a);
	}
	for (int i = 0; i < 2; i++) {
		if (beam_from[i].w <= 0.0) {
			continue;
		}
		// Where the mirrored line of sight passes the middle of the shaft, and how far from it.
		vec3 off = place - beam_from[i].xyz;
		vec3 side = cross(ray, beam_way[i]);
		float apart = max(dot(side, side), 1e-4);
		float along = dot(cross(beam_way[i], off), side) / apart;
		float miss = abs(dot(off, side)) / sqrt(apart) / beam_from[i].w;
		float core = max(0.0, 1.0 - miss * miss);
		mirror += beam_colour * 0.17 * core * core * step(0.0, along);
	}
	float glance = 0.045 + 0.955 * pow(1.0 - facing, 4.0);

	ALBEDO = mix(vec3(0.020, 0.017, 0.014), vec3(0.008, 0.011, 0.011), water);
	EMISSION = (mirror * glance + vec3(0.20, 0.22, 0.21) * min(rings.z, 1.0)) * water;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mix(vec3(0.0, 1.0, 0.0), up, water));
	ROUGHNESS = mix(0.36, 0.10, water);
	SPECULAR = 0.35;
	RADIANCE = vec4(mirror * 0.3, 1.0);
	// The bed shows through the shallows and is gone in the deep.
	ALPHA = mix(0.52 * wet, mix(0.62, 0.93, deep), water) * smoothstep(-0.25, 0.10, out_m);
}
