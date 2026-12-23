// World 1 floor, from one tile read at three sizes (tools/bake_ground_tile.gd). No loop and
// no branch: on the machine this was timed on, arithmetic and skipped code both cost a frame.
#ifndef SCRAPKEEP_GROUND_CANYON
#define SCRAPKEEP_GROUND_CANYON

global uniform sampler2D ground_tile : filter_linear_mipmap_anisotropic, repeat_enable;

// Varnished and pale sandstone, linear.
const vec3 CANYON_DARK = vec3(0.115, 0.070, 0.052);
const vec3 CANYON_PALE = vec3(0.380, 0.250, 0.160);

float canyon_luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

// masks as world_ground has them: road, gravel, slab, mud. field: road, rock foot, grade, water.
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
	vec4 broad = textureGrad(ground_tile, ALONG * q / BROAD, ALONG * dx / BROAD, ALONG * dy / BROAD);
	vec4 mid = textureGrad(ground_tile, AWRY * q / MID + 0.37, AWRY * dx / MID, AWRY * dy / MID);
	vec4 fine = textureGrad(ground_tile, ASKEW * q / FINE, ASKEW * dx / FINE, ASKEW * dy / FINE);

	// Tone changes every few tens of metres, so that speed can be felt.
	s.ah.rgb *= mix(vec3(0.72, 0.69, 0.70), vec3(1.22, 1.20, 1.14), smoothstep(0.25, 0.75, mix(mid.r, broad.r, 0.35)));

	float sand = 0.0;
	float road = 0.0;
	float silt = 0.0;
	float windrow = 0.0;
	float talus = 0.0;
	float ragged = fine.r - 0.5;
	float wander = mid.g - 0.5;
	float flat_ground = 1.0 - smoothstep(0.1, 0.24, field.b);
	float off_road = smoothstep(4.0, 5.6, field.r + 1.3 * wander + 0.35 * ragged);
	float open_ground = flat_ground * off_road * (1.0 - max(masks.a, masks.b));
	// A wash: pale silt down the middle, a dark cut edge, stony bars beside it.
	float to_water = field.a + 1.5 * wander + 0.5 * ragged;
	float shore = min(max(lx, ly), 1.5);
	silt = (1.0 - smoothstep(1.3 - shore, 1.55 + shore, to_water)) * flat_ground;
	float cut_edge = smoothstep(1.3 - shore, 1.55 + shore, to_water) * (1.0 - smoothstep(1.6, 2.2 + shore, to_water))
			* flat_ground * (1.0 - smoothstep(0.2, 1.0, shore));
	float bar = smoothstep(1.9, 2.5, to_water) * (1.0 - smoothstep(4.5, 6.5, to_water)) * off_road;
	float from_road = field.r + 1.3 * wander + 0.35 * ragged;
	road = (1.0 - smoothstep(3.9, 4.5, from_road)) * (1.0 - masks.a);
	windrow = smoothstep(3.6, 4.5, from_road) * (1.0 - smoothstep(5.2, 6.6, from_road));
	float to_wall = field.g + 1.8 * wander + 0.6 * ragged;
	talus = 1.0 - smoothstep(1.2, 4.6, to_wall);

	// Sand lies in long sheets, stones are left where the wind scoured it off.
	// A border is as soft as a pixel is long, or it crawls far off.
	float soft = 0.012 + 0.05 * min(max(lx, ly), 3.0);
	float sheet = mix(broad.g, mid.g, 0.45) + 0.26 * ragged;
	float lag = mix(broad.r, 1.0 - mid.g, 0.45) - 0.26 * (fine.g - 0.5);
	sand = smoothstep(0.57 - 2.0 * soft, 0.57 + 2.0 * soft, sheet) * open_ground;
	float pave = smoothstep(0.58 - 3.0 * soft, 0.58 + 3.0 * soft, lag) * open_ground * (1.0 - sand);
	float light = canyon_luma(s.ah.rgb);
	s.ah.rgb = mix(s.ah.rgb, light * vec3(2.0, 1.48, 1.0) + vec3(0.035, 0.022, 0.01), 0.68 * sand);
	s.slope *= 1.0 - 0.8 * sand;
	s.ah.rgb = mix(s.ah.rgb, light * vec3(1.0, 0.80, 0.68), 0.6 * pave);
	// Dry mud and bare rock are the same red country as the sand round them, only paler.
	s.ah.rgb = mix(s.ah.rgb, canyon_luma(s.ah.rgb) * vec3(1.62, 0.98, 0.52), 0.9 * smoothstep(0.0, 0.5, masks.a));
	s.ah.rgb *= mix(vec3(1.0), vec3(1.16, 0.97, 0.78), masks.b);
	s.ah.rgb = mix(s.ah.rgb, canyon_luma(s.ah.rgb) * vec3(1.85, 1.66, 1.40) + vec3(0.03), 0.8 * silt);
	s.slope *= 1.0 - 0.85 * silt;
	s.ah.rgb *= 1.0 - 0.42 * cut_edge;
	s.ah.rgb = mix(s.ah.rgb, s.ah.rgb * vec3(0.72, 0.66, 0.66), bar);
	// Road: paler where it is graded, two ruts polished by wheels.
	s.ah.rgb = mix(s.ah.rgb, canyon_luma(s.ah.rgb) * vec3(1.62, 1.38, 1.12) + vec3(0.025, 0.018, 0.01), 0.6 * road);
	float rut_off = abs(field.r + 0.55 * wander - 1.15);
	float rut = 1.0 - smoothstep(0.17, 0.30 + pixel, rut_off);
	float lip = smoothstep(0.24, 0.36, rut_off) * (1.0 - smoothstep(0.38, 0.56 + pixel, rut_off));
	s.ah.rgb *= 1.0 + (0.30 * rut - 0.22 * lip) * road * (1.0 - smoothstep(0.08, 0.4, pixel));
	s.slope *= 1.0 - 0.7 * rut * road;
	// Bare rock shows as plates with a broken rim.
	float chip = masks.b * (1.0 - road) * (1.0 - silt) + 0.5 * (fine.g - 0.5);
	float rim = smoothstep(0.16, 0.3, chip) * (1.0 - smoothstep(0.36, 0.56, chip)) * step(0.05, masks.b);
	s.ah.rgb *= 1.0 - 0.36 * rim * (1.0 - smoothstep(0.15, 0.8, pixel));
	s.ah.rgb *= 1.0 - 0.3 * (1.0 - smoothstep(0.2, 1.3, to_wall));
	// Wind ripples, in short fields where the sand lies loose.
	float ripples = sand * smoothstep(0.3, 0.55, mid.r) * (1.0 - smoothstep(0.04, 0.11, pixel));
	float phase = dot(q, vec2(0.906, 0.423)) * TAU / 0.46 + 7.0 * fine.g + 2.5 * fine.r + 11.0 * broad.g;
	s.slope += vec3(0.906, 0.0, 0.423) * (cos(phase) * 0.2 * ripples);
	s.ah.rgb *= 1.0 + 0.045 * sin(phase) * ripples;
	// Loose stones, more of them where the wind, a wheel or a fall of rock left them.
	float density = (0.34 + 0.6 * pave + 0.6 * talus + 0.55 * windrow) * (1.0 - 0.8 * sand) * (1.0 - 0.9 * road)
			* (1.0 - 0.9 * silt) * (1.0 - masks.a);
	float pebble = smoothstep(-0.06, 0.06, 2.0 * fine.b - 2.0 + density);
	// Half its own rock, half the dust of where it lies. Its faces differ in tone, so it
	// keeps its shape where no sun reaches.
	vec3 own = mix(CANYON_DARK, CANYON_PALE, fract(fine.b * 7.0));
	vec3 body = mix(own, s.ah.rgb * (0.55 + 2.2 * canyon_luma(own)), 0.45);
	s.ah.rgb = mix(s.ah.rgb, body * (0.5 + fine.a) * (0.7 + 0.55 * s.ah.a), pebble);
	s.slope *= 1.0 - 0.7 * pebble;
	s.roughness = mix(s.roughness, 0.84, pebble);
}

#endif
