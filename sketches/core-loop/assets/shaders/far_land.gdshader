shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

// Land beyond a park's edge, 0.8 to 12 km out. Slopes, sun shadow and open sky come
// from maps made with the heights (tools/far_land.py).
uniform sampler2DArray shape : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray clear : filter_linear_mipmap, repeat_disable;
uniform float shape_layer = 0.0;
uniform float clear_layer = 0.0;
uniform float mark_layer = 4.0;
uniform float mined = 0.0;
uniform float granite = 0.0;
uniform float half_m = 3072.0;
// Where the middle of the place lies that this land surrounds.
uniform vec3 home = vec3(0.0);
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_colour : source_color = vec3(1.0, 0.85, 0.65);
uniform float sun_energy = 1.5;
uniform vec3 sky_colour : source_color = vec3(0.55, 0.62, 0.80);
uniform float sky_energy = 0.4;
uniform vec3 fill_way = vec3(0.0, 1.0, 0.0);
uniform vec3 fill_colour : source_color = vec3(0.55, 0.72, 0.89);
uniform float fill_energy = 0.0;
uniform vec3 bounce_colour : source_color = vec3(0.75, 0.45, 0.30);
uniform vec3 plant_colour : source_color = vec3(0.37, 0.36, 0.25);
uniform float plant_share = 0.55;
// The bed table of the near cliffs (src/core/rock_beds.gd): colour, and hardness in alpha.
uniform sampler2D country_beds : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 country_dip = vec3(0.0, 0.0, 48.0);
uniform float country_share = 0.0;
uniform float lake_level = -10000.0;
uniform float cloud_shade = 0.6;
uniform vec2 cloud_wind = vec2(9.0, 4.0);
#include "res://assets/shaders/bank_within.gdshaderinc"
#include "res://assets/shaders/far_air.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/far_depth.gdshaderinc"
#include "res://assets/shaders/far_cloud.gdshaderinc"

varying vec3 place;
varying vec2 own;

void vertex() {
	own = VERTEX.xz;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - home;
	POSITION = far_place(MODELVIEW_MATRIX * vec4(VERTEX, 1.0), PROJECTION_MATRIX);
}

// One scan, read once per wall direction with the tile spread over tens of metres.
vec4 stone(float layer, vec3 p, vec3 dx, vec3 dy, vec2 side, float metres) {
	vec4 a = textureGrad(world_ah, vec3(vec2(p.z, -p.y) / metres, layer), dx.zy / metres, dy.zy / metres);
	vec4 b = textureGrad(world_ah, vec3(vec2(p.x, -p.y) / metres, layer), dx.xy / metres, dy.xy / metres);
	return mix(b, a, side.x);
}

// The level that is four pixels wide, whatever the size of the scans.
vec3 mean(float layer) {
	return textureLod(world_ah, vec3(0.5, 0.5, layer), log2(float(textureSize(world_ah, 0).x)) - 2.0).rgb;
}

// One plant to a cell, most small and a few large. x leaf, y the shadow it throws, z its own tone.
vec3 plant(vec2 at, float share, float least, float more, float ragged, vec2 shade_way) {
	vec2 seat = floor(at);
	vec2 off = fract(at) - 0.5 - 0.5 * (vec2(world_grain(seat + 5.0), world_grain(seat + 77.0)) - 0.5);
	float size = world_grain(seat + 57.0);
	float wide = least + more * size * size;
	float here = step(world_grain(seat + 13.0), share);
	return vec3(here * smoothstep(1.05, 0.75, length(off) / wide + ragged),
			here * smoothstep(1.25, 0.60, length(off + shade_way * wide * 0.55) / wide + 0.6 * ragged), world_grain(seat + 31.0));
}

void fragment() {
	// Two parks share a ring, turned, so its slopes turn with it. The sun is each park's own.
	vec2 at = own / (2.0 * half_m) + 0.5;
	vec3 n;
	n.x = texture(shape, vec3(at, shape_layer)).r * 2.0 - 1.0;
	n.z = texture(shape, vec3(at, shape_layer + 1.0)).r * 2.0 - 1.0;
	n.y = sqrt(max(0.02, 1.0 - dot(n.xz, n.xz)));
	n = normalize(mat3(MODEL_MATRIX) * n);
	float open_sky = texture(shape, vec3(at, shape_layer + 2.0)).r;
	float clearing = texture(clear, vec3(place.xz / (2.0 * half_m) + 0.5, clear_layer)).r;
	float mark = texture(shape, vec3(at, mark_layer)).r;
	float spoil = mined * smoothstep(0.45, 0.10, mark);
	float lava = mined * smoothstep(0.62, 0.95, mark);
	float wash = (1.0 - mined) * mark;
	float face = smoothstep(0.17, 0.40, 1.0 - n.y);
	float pixel = max(length(fwidth(place.xz)), fwidth(place.y));
	// Beds run nearly level through every wall and lean a little across the land.
	float broad = world_patch(place.xz / 640.0);
	float y = place.y + 11.0 * broad + 3.0 * world_patch(place.xz / 90.0) + place.x * 0.0035;
	float thick = world_patch(vec2(y / 23.0, 4.7));
	float thin = mix(world_patch(vec2(y / 5.3, 19.3)), 0.5, smoothstep(1.5, 5.0, pixel));
	float hard = smoothstep(0.30, 0.72, 0.66 * thick + 0.34 * thin);
	// The same beds as near rock at the rim. Far away the dip levels out and the beds wander.
	float far_out = dot(place.xz, place.xz) / (2500.0 * 2500.0);
	float level = place.y + dot(place.xz, country_dip.xy) / sqrt(1.0 + far_out)
			+ smoothstep(0.1, 0.6, far_out) * (9.0 * broad + 3.0 * world_patch(place.xz / 170.0));
	// Out there the same beds draw together and spread apart, so thick cliffs stand over thin ledges.
	float apart = smoothstep(0.25, 0.9, far_out);
	level += apart * 40.0 * world_patch(vec2(level / 105.0, 7.7));
	vec4 bed = textureGrad(country_beds, vec2(0.5, level / country_dip.z), vec2(0.0, dFdx(level)) / country_dip.z,
			vec2(0.0, dFdy(level)) / country_dip.z);
	hard = mix(hard, bed.a, country_share);
	vec2 side = pow(abs(n.xz) + 0.02, vec2(4.0));
	side /= side.x + side.y;
	vec3 q = vec3(place.x, y, place.z);
	vec3 dx = dFdx(q);
	vec3 dy = dFdy(q);
	vec4 shale = stone(world_beds.y, q, dx, dy, side, 34.0);
	vec4 block = stone(world_beds.z, q, dx, dy, side, 88.0);
	vec4 wall = mix(shale, block, hard);
	wall.rgb = mix(wall.rgb, stone(world_beds.w, q, dx, dy, side, 57.0).rgb,
			0.6 * smoothstep(0.5, 0.8, world_patch(vec2(dot(place.xz, vec2(0.021, -0.017)), y * 0.006))));
	vec3 rock = wall.rgb * vec3(1.09, 0.81, 0.78) * (0.72 + 0.62 * thick) * (0.8 + 0.45 * thin);
	// The scan gives the grain, the table the colour. Whole formations differ a little in tone.
	vec3 grain = wall.rgb / max(mix(mean(world_beds.y), mean(world_beds.z), hard), vec3(0.02));
	vec3 country = bed.rgb * clamp(grain, 0.35, 2.2) * mix(0.86, 0.62, apart) * (1.0 + mix(0.33, 1.15, apart) * world_patch(vec2(level / 92.0, 2.3)));
	// Beds pinch out along a wall, and rubble slopes hide them.
	float bedded = smoothstep(0.26, 0.46, 1.0 - n.y) * mix(1.0, smoothstep(0.22, 0.58, world_patch(vec2(dot(place.xz, vec2(0.7, -0.7)) / 420.0, level / 41.0))), apart);
	// Sheer walls break in upright joints and weep dark varnish, which hides much of the banding there.
	float sheer = smoothstep(0.52, 0.80, 1.0 - n.y);
	vec3 plain = textureLod(country_beds, vec2(0.5), 9.0).rgb;
	vec3 smooth_rock = plain * clamp(grain, 0.35, 2.2) * (0.80 + 0.40 * world_patch(vec2(level / 92.0, 2.3)));
	country = mix(smooth_rock, country, bedded);
	country = mix(country, plain * clamp(grain, 0.35, 2.2) * (0.9 + 0.55 * bed.a), mix(0.55, 0.30, apart) * sheer);
	rock = mix(rock, country, country_share);
	float joint = side.x * world_patch(vec2(place.z / 11.0, y / 130.0)) + side.y * world_patch(vec2(place.x / 11.0, y / 130.0));
	float weep = side.x * world_patch(vec2(place.z / 37.0, y / 260.0 + 3.0)) + side.y * world_patch(vec2(place.x / 37.0, y / 260.0 + 3.0));
	rock *= 1.0 - sheer * (0.46 * smoothstep(0.50, 0.85, weep) + 0.30 * smoothstep(0.62, 0.92, joint) * (1.0 - smoothstep(3.0, 9.0, pixel)));
	rock *= 1.0 + 0.22 * sheer * smoothstep(0.45, 0.12, weep);
	// Rubble skirts carry the rock's colour, bleached and mixed with soil.
	vec3 soil = mean(world_floor_layers.x);
	vec3 dust = mean(world_floor_layers.y);
	float drift = world_patch(place.xz / 210.0) * 0.6 + world_patch(place.xz / 47.0) * 0.4;
	vec3 floor_c = mix(soil, dust, 0.45 + 0.5 * drift);
	// Two sizes of the same scan, so neither its tile nor its stones can be read from here.
	vec3 scan = textureGrad(world_ah, vec3(place.xz / 19.0, world_floor_layers.x), dx.xz / 19.0, dy.xz / 19.0).rgb
			+ textureGrad(world_ah, vec3(place.zx / 73.0 + 0.4, world_floor_layers.x), dx.zx / 73.0, dy.zx / 73.0).rgb;
	floor_c *= mix(vec3(1.0), scan / max(2.0 * soil, vec3(0.02)), 0.7);
	// Dust in the pores takes the redness out of level ground.
	floor_c = mix(vec3(dot(floor_c, vec3(0.3, 0.59, 0.11))), floor_c, 0.74) * 1.18;
	// Red country has the park's own sand: warm and pale, with red soil showing through in tongues.
	float tongue = smoothstep(0.47, 0.60, world_patch(place.xz / vec2(88.0, 52.0) + 0.9 * world_patch(place.xz / 31.0)));
	floor_c *= mix(vec3(1.0), mix(vec3(1.95, 1.50, 1.05), vec3(1.65, 0.98, 0.66), tongue), country_share);
	// Dry washes run pale through darker ground, gravel gathers where water slows.
	floor_c *= 0.82 + 0.42 * world_patch(vec2(dot(place.xz, vec2(0.8, 0.6)) / 38.0, dot(place.xz, vec2(-0.6, 0.8)) / 145.0));
	// Sage and juniper stand apart from each other, thick in the hollows and thin on the rises.
	// Past the size of a pixel they become a dull stain of the same mean.
	float thick_in = smoothstep(0.30, 0.75, 0.6 * world_patch(place.xz / 160.0 + 9.0) + 0.4 * world_patch(place.xz / 41.0));
	thick_in = mix(max(thick_in, 0.34), 1.0, 0.7 * smoothstep(0.01, 0.07, wash)) * (1.0 - smoothstep(0.10, 0.25, wash));
	thick_in = mix(thick_in, 0.10 + 0.95 * smoothstep(0.32, 0.66, 0.6 * world_patch(place.xz / 130.0 + 9.0) + 0.4 * world_patch(place.xz / 27.0)), mined) * (1.0 - spoil) * (1.0 - 0.8 * lava);
	float level_ground = smoothstep(mix(0.80, 0.70, mined), mix(0.95, 0.86, mined), n.y);
	// Sand lies pale where water ran and where wheels went.
	floor_c = mix(floor_c, vec3(0.56, 0.375, 0.235) * (0.85 + 0.3 * drift) * mix(vec3(1.0), scan / max(2.0 * soil, vec3(0.02)), 0.5), 0.68 * smoothstep(0.07, 0.34, wash) * smoothstep(0.86, 0.95, n.y));
	float ragged_edge = 0.55 * (world_patch(place.xz / 0.8) - 0.5) + 0.35 * (world_patch(place.xz / 2.1) - 0.5);
	vec2 shade_way = sun_way.xz * min(0.55 / max(sun_way.y, 0.2), 1.6);
	vec3 tuft = plant(place.xz / 2.3, 0.55 * thick_in, 0.10, 0.18, ragged_edge * 1.4, shade_way);
	vec3 bush = plant(place.xz / 6.5, 0.85 * thick_in, 0.09, 0.27, ragged_edge, shade_way);
	// Farther out only junipers stand out, one to a wider cell.
	vec3 tree = plant(place.xz / 17.0, 0.7 * thick_in, 0.07, 0.11, ragged_edge * 0.7, shade_way) * smoothstep(0.12, 0.5, pixel);
	float stain = 0.16 * thick_in;
	tuft.xy = mix(tuft.xy * 0.55, vec2(0.0), smoothstep(0.35, 1.1, pixel));
	bush.xy = mix(bush.xy, vec2(stain * 0.5), smoothstep(1.2, 3.6, pixel));
	tree.xy = mix(tree.xy, vec2(stain * 0.6), smoothstep(3.5, 9.0, pixel));
	float growing = mix(min(plant_share * 1.5, 0.92), 0.92, mined) * level_ground;
	float leaf = growing * max(max(bush.x, tree.x), tuft.x);
	float shaded = growing * max(max(bush.y, tree.y), tuft.y);
	// Some bushes are grey sage, some green, and the crown catches light the foot does not get.
	vec3 leaves = mix(plant_colour, plant_colour * vec3(1.45, 1.30, 1.25) + 0.02, bush.z) * (0.75 + 0.9 * ragged_edge + 0.35 * bush.z);
	floor_c = mix(floor_c * (1.0 - 0.6 * shaded), leaves, leaf);
	float skirt = smoothstep(0.985, 0.90, n.y);
	floor_c = mix(floor_c, mix(mean(world_beds.z) * vec3(1.09, 0.81, 0.78), plain, country_share)
			* (0.75 + 0.5 * drift), 0.55 * skirt);
	// Mining country: dry grey-green hills, pale dumps streaked with ochre, black lava.
	vec3 hill = mix(vec3(0.200, 0.205, 0.125), vec3(0.300, 0.262, 0.175), drift) * (0.7 + 0.6 * dot(scan, vec3(0.17)) / max(dot(soil, vec3(0.33)), 0.02));
	// Straw grass lies over it in drifts, grit and pale silt show where it thins.
	float straw = smoothstep(0.35, 0.68, 0.55 * world_patch(place.xz / vec2(120.0, 70.0) + 3.0) + 0.45 * world_patch(place.xz / 19.0));
	hill = mix(hill * vec3(1.18, 1.02, 1.06), hill * vec3(0.86, 0.88, 0.74), straw);
	hill = mix(hill, vec3(0.40, 0.355, 0.285) * (0.6 + 0.8 * dot(scan, vec3(0.17)) / max(dot(soil, vec3(0.33)), 0.02)), 0.6 * smoothstep(0.60, 0.80, world_patch(place.xz / vec2(64.0, 150.0) + 21.0)));
	floor_c = mix(floor_c, mix(hill * (1.0 - 0.6 * shaded), leaves * 0.8, leaf), mined);
	vec3 tip = mix(vec3(0.46, 0.435, 0.385), vec3(0.47, 0.345, 0.195), smoothstep(0.45, 0.70, world_patch(vec2(dot(place.xz, vec2(0.6, 0.8)) / 130.0, place.y / 55.0))));
	tip *= 0.78 + 0.4 * world_patch(vec2(dot(place.xz, vec2(0.8, -0.6)) / 9.0, place.y / 70.0));
	rock = mix(rock, mix(rock, hill * 1.1, 0.72), mined);
	vec3 base = mix(floor_c, rock, face);
	base = mix(base, tip * clamp(grain, 0.6, 1.5), spoil);
	base = mix(base, vec3(0.075, 0.068, 0.064) * (0.7 + 0.8 * drift), lava);
	// High country: pale granite with turf on every bench, as highdraft_surface.gdshaderinc has it near by.
	if (granite > 0.0) {
		vec3 grey = vec3(0.330, 0.308, 0.276) * clamp(dot(grain, vec3(0.33)), 0.45, 1.7) * (0.72 + 0.55 * thick) * (0.88 + 0.24 * joint);
		vec3 turf = mix(vec3(0.225, 0.190, 0.075), vec3(0.098, 0.122, 0.036), drift);
		base = mix(turf, grey, smoothstep(0.10, 0.34, 1.0 - n.y + 0.12 * (drift - 0.5)));
	}
	// A lake that rises and falls leaves a pale crust on its walls, and a dark wet line below it.
	if (lake_level > -5000.0) {
		float above = place.y - lake_level;
		float shore = smoothstep(0.03, 0.09, texture(shape, vec3(at, shape_layer + 3.0)).r);
		float ragged = 2.4 * world_patch(place.xz / 27.0) + 1.2 * world_patch(place.xz / 7.0);
		float crust = shore * smoothstep(9.5, 7.6, above + ragged) * (0.55 + 0.45 * face);
		base = mix(base, vec3(0.52, 0.45, 0.375) * (0.75 + 0.5 * wall.a), 0.8 * crust);
		base *= 1.0 - 0.5 * shore * smoothstep(1.6, 0.4, above + 0.3 * ragged);
	}
	// Cracks and ledges too small for the map tip the light.
	float relief = (wall.a - 0.5) * face;
	float sun = smoothstep(0.40, 0.60, clearing) * max(dot(n, sun_way) + relief * 0.35, 0.0);
	// Shadows of the clouds wander over the land, not over the park or its rim.
	vec2 sail = place.xz - cloud_wind * TIME;
	float cloud = 0.68 * world_patch(sail / 1700.0) + 0.24 * world_patch(sail / 520.0) + 0.08 * world_patch(sail / 170.0);
	sun *= 1.0 - cloud_shade * smoothstep(0.52, 0.64, cloud) * smoothstep(900.0, 1700.0, length(place.xz));
	float open = open_sky * (0.60 + 0.40 * n.y) * (1.0 + 0.5 * relief);
	vec3 light = sun_colour * sun_energy * sun + sky_colour * sky_energy * open
			+ fill_colour * fill_energy * max(dot(n, fill_way), 0.0) * open_sky
			+ bounce_colour * sun_colour * sun_energy * 0.26 * (0.35 + 0.65 * open_sky) * (1.0 - 0.85 * n.y);
	vec3 toward = normalize(place - (CAMERA_POSITION_WORLD - home));
	vec3 through = air_through((CAMERA_POSITION_WORLD - home), place);
	vec3 seen = base * light;
	if (sea_level > -5000.0) {
		// Cloud laps against the rock and thins out above its own top.
		float over = place.y - sea_level - sea_top(place.xz, TIME);
		over -= 46.0 * world_patch(vec2(dot(place.xz, vec2(0.7, 0.7)) / 70.0 - 0.05 * TIME, place.y / 24.0)) - 12.0;
		vec3 mist = cloud_light(sun_colour * sun_energy, sky_colour * sky_energy, 0.30);
		seen = mix(mist, seen, 1.0 - exp(-max(over, 0.0) / 30.0));
	}
	ALBEDO = under_park_fog(seen * through + air_light(toward) * (1.0 - through), toward, distance((CAMERA_POSITION_WORLD - home), place));
	ALBEDO = behind_bank(ALBEDO, VERTEX, INV_VIEW_MATRIX);
}
