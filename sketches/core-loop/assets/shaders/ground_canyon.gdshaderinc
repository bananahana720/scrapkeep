// World 1 floor, from one tile read at three sizes (tools/bake_ground_tile.gd). No loop, and
// one branch: the finest size is not read where it is too far off to show.
#ifndef SCRAPKEEP_GROUND_CANYON
#define SCRAPKEEP_GROUND_CANYON

// The country the floor lays over the whole park: tone, sand sheets, paved ground, washes and
// the road. Without this line the floor is the plain one, with only ripples and gravel near
// walls and roads.
#define CANYON_COUNTRY

global uniform sampler2D ground_tile : filter_linear_mipmap_anisotropic, repeat_enable;

// Varnished and pale sandstone, linear.
const vec3 CANYON_DARK = vec3(0.115, 0.070, 0.052);
const vec3 CANYON_PALE = vec3(0.380, 0.250, 0.160);
const vec3 CANYON_SAND = vec3(0.46, 0.267, 0.155);

float canyon_luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// masks as world_ground has them: road, gravel, slab, mud. field: road, rock foot, grade, water.
// Where two kinds of ground meet, one thins into the other over a few metres, stone by stone.
// Nothing is drawn along a border.
void canyon_floor(inout WorldScan s, vec3 p, vec4 field, vec4 masks, vec2 dx, vec2 dy) {
	const mat2 ALONG = mat2(vec2(0.819, 0.574), vec2(-0.574, 0.819));
	const mat2 AWRY = mat2(vec2(0.669, 0.743), vec2(-0.743, 0.669));
	const mat2 ASKEW = mat2(vec2(0.921, -0.391), vec2(0.391, 0.921));
	// Patches lie long with the wind. No period is short enough to be seen twice at a glance.
	const vec2 BROAD = vec2(431.0, 263.0);
	const vec2 MID = vec2(229.0, 137.0);
	const float FINE = 9.1;
	vec2 q = p.xz;
	float lx = length(dx);
	float ly = length(dy);
	// A pixel lies long on flat ground seen low. Take a size between its two sides.
	float pixel = mix(sqrt(lx * ly), max(lx, ly), 0.45);
	// Its short side grows with distance alone: 0.1 m is about 60 m off.
	float across = min(lx, ly);
	float near = 1.0 - smoothstep(0.06, 0.1, across);
	vec4 broad = textureGrad(ground_tile, ALONG * q / BROAD, ALONG * dx / BROAD, ALONG * dy / BROAD);
	vec4 mid = textureGrad(ground_tile, AWRY * q / MID + 0.37, AWRY * dx / MID, AWRY * dy / MID);
	vec4 fine = vec4(0.5, 0.5, 0.0, 0.5);
	if (near > 0.0) {
		fine = mix(fine, textureGrad(ground_tile, ASKEW * q / FINE, ASKEW * dx / FINE, ASKEW * dy / FINE), near);
	}

	float ragged = fine.r - 0.5;
	// Each stone's own tone: added to a border, it lets stones cross it one by one.
	float grain = fine.a - 0.5;
	float wander = mid.g - 0.5;
	float flat_ground = 1.0 - smoothstep(0.1, 0.24, field.b);
	float off_road = smoothstep(3.6, 6.4, field.r + 1.3 * wander + 0.8 * ragged + 1.6 * grain);
	float open_ground = flat_ground * off_road * (1.0 - max(masks.a, masks.b));
	float from_road = field.r + 1.3 * wander + 0.35 * ragged + 1.2 * grain;
	float road = (1.0 - smoothstep(3.4, 5.0, from_road)) * (1.0 - masks.a);
	float windrow = smoothstep(3.6, 4.5, from_road) * (1.0 - smoothstep(5.2, 6.6, from_road));
	float to_wall = field.g + 1.8 * wander + 0.6 * ragged;
	float talus = 1.0 - smoothstep(1.2, 4.6, to_wall);
	// A border is as soft as a pixel is long, or it crawls far off.
	float soft = 0.07 + 0.03 * min(max(lx, ly), 3.0);
	float sheet = mix(broad.g, mid.g, 0.45) + 0.12 * ragged + 0.12 * grain;
	float sand = smoothstep(0.57 - soft, 0.57 + soft, sheet) * open_ground;
	float pave = 0.0;
	float silt = 0.0;

#ifdef CANYON_COUNTRY
	// Tone changes every few tens of metres, so that speed can be felt.
	s.ah.rgb *= vec3(1.08, 1.064, 1.03) * mix(0.86, 1.14, smoothstep(0.25, 0.75, mix(mid.r, broad.r, 0.35)));
	// Stones are left where the wind scoured the sand off.
	float lag = mix(broad.r, 1.0 - mid.g, 0.45) - 0.12 * (fine.g - 0.5) + 0.12 * grain;
	pave = smoothstep(0.58 - soft, 0.58 + soft, lag) * open_ground * (1.0 - sand);
	// Dry mud and bare rock are the same red country as the sand round them, only paler.
	s.ah.rgb = mix(s.ah.rgb, canyon_luma(s.ah.rgb) * vec3(1.62, 0.98, 0.52), 0.9 * smoothstep(0.0, 0.5, masks.a));
	s.ah.rgb *= mix(vec3(1.0), vec3(1.12, 0.99, 0.84), masks.b);
	// A wash: the ground's own colour, a little paler down the middle.
	float to_water = field.a + 1.5 * wander + 0.5 * ragged + 1.4 * grain;
	silt = (1.0 - smoothstep(0.5, 2.6 + min(max(lx, ly), 1.5), to_water)) * flat_ground;
	s.ah.rgb *= 1.0 + 0.2 * silt;
	s.slope *= 1.0 - 0.7 * silt;
	// Road: paler where it is graded, two ruts polished by wheels.
	s.ah.rgb = mix(s.ah.rgb, canyon_luma(s.ah.rgb) * vec3(1.75, 1.30, 0.85) + vec3(0.02, 0.012, 0.006), 0.6 * road);
	float rut_off = abs(field.r + 0.55 * wander - 1.15);
	float rut = 1.0 - smoothstep(0.17, 0.30 + pixel, rut_off);
	float lip = smoothstep(0.24, 0.36, rut_off) * (1.0 - smoothstep(0.38, 0.56 + pixel, rut_off));
	s.ah.rgb *= 1.0 + (0.30 * rut - 0.22 * lip) * road * (1.0 - smoothstep(0.08, 0.4, pixel));
	s.slope *= 1.0 - 0.7 * rut * road;
#else
	// Sand only where it drifts against a wall or along a road.
	sand *= near * max(1.0 - smoothstep(6.0, 14.0, to_wall),
			smoothstep(3.6, 4.5, from_road) * (1.0 - smoothstep(8.0, 14.0, from_road)));
#endif
	s.ah.rgb = mix(s.ah.rgb, CANYON_SAND * (0.86 + 0.28 * s.ah.a), 0.66 * sand);
	s.slope *= 1.0 - 0.68 * sand;

	s.ah.rgb *= 1.0 - 0.3 * (1.0 - smoothstep(0.2, 1.3, to_wall));
	// Wind ripples, in short fields where the sand lies loose. They are gone before they are
	// small enough on the screen to shimmer.
	float ripples = sand * smoothstep(0.3, 0.55, mid.r) * (1.0 - smoothstep(0.025, 0.055, across))
			* (1.0 - smoothstep(0.04, 0.11, pixel));
	float phase = dot(q, vec2(0.906, 0.423)) * TAU / 0.46 + 7.0 * fine.g + 2.5 * fine.r + 11.0 * broad.g;
	s.slope += vec3(0.906, 0.0, 0.423) * (cos(phase) * 0.2 * ripples);
	s.ah.rgb *= 1.0 + 0.045 * sin(phase) * ripples;
	// Loose stones, more of them where the wind, a wheel or a fall of rock left them.
	float density = 0.6 * talus + 0.55 * windrow;
#ifdef CANYON_COUNTRY
	density += 0.34 + 0.35 * pave;
#endif
	density *= (1.0 - 0.8 * sand) * (1.0 - 0.9 * road) * (1.0 - 0.9 * silt) * (1.0 - masks.a);
	float pebble = smoothstep(0.0, 0.12, 2.0 * fine.b - 2.0 + density);
	// Half its own rock, half the dust of where it lies. Its faces differ in tone, so it
	// keeps its shape where no sun reaches.
	vec3 own = mix(CANYON_DARK, CANYON_PALE, fract(fine.b * 7.0));
	vec3 body = mix(own, s.ah.rgb * (0.7 + 2.2 * canyon_luma(own)), 0.6);
	s.ah.rgb = mix(s.ah.rgb, body * (0.5 + fine.a) * (0.7 + 0.55 * s.ah.a), pebble);
	s.slope *= 1.0 - 0.7 * pebble;
	s.roughness = mix(s.roughness, 0.84, pebble);
}

#endif
