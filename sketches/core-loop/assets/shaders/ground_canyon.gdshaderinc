// World 1 floor. Big patches the eye reads at speed (sand sheets, stony pavement, washes),
// a graded road with its ruts, wheel tracks across the flats and rubble under the walls.
#ifndef SCRAPKEEP_GROUND_CANYON
#define SCRAPKEEP_GROUND_CANYON

#include "res://assets/shaders/ground_marks.gdshaderinc"

// Varnished, rust red and pale sandstone, linear.
const mat3 CANYON_STONE = mat3(vec3(0.115, 0.070, 0.052), vec3(0.175, 0.092, 0.060), vec3(0.380, 0.250, 0.160));

float canyon_luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void canyon_stones(inout WorldScan s, vec2 p, float cell, float density, float pixel, float salt, float relief) {
	Stones st = ground_stones(p, cell, density, pixel, salt, CANYON_STONE, s.ah.a);
	// Half its own rock, half the dust of where it lies: never a black hole in the shade.
	// Its faces differ in tone, so it keeps its shape where no sun reaches.
	vec3 body = mix(st.color, s.ah.rgb * (0.55 + 2.2 * canyon_luma(st.color)), 0.45);
	s.ah.rgb = mix(s.ah.rgb, body * (0.66 + 0.68 * st.facet) * (0.7 + 0.55 * s.ah.a), st.cover);
	s.slope = mix(s.slope, vec3(st.slope.x, 0.0, st.slope.y) * relief, st.cover);
	s.roughness = mix(s.roughness, 0.84, st.cover);
}

// Metres, about, to the nearest crack between blocks: cells 2.4 by 1.35 m.
float canyon_joints(vec2 p) {
	vec2 cell = floor(p);
	vec2 inside = p - cell;
	float first = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 offset = vec2(float(x), float(y));
			float away = length(offset + 0.15 + 0.7 * ground_hash(cell + offset).xy - inside);
			if (away < first) {
				second = first;
				first = away;
			} else {
				second = min(second, away);
			}
		}
	}
	return (second - first) * 0.85;
}

// masks as world_ground has them: road, gravel, slab, mud. field: road, rock foot, grade, water.
void canyon_floor(inout WorldScan s, vec3 p, vec4 field, vec4 masks, vec2 dx, vec2 dy) {
	float lx = length(dx);
	float ly = length(dy);
	// A pixel lies long on flat ground seen low. Take a size between its two sides.
	float pixel = mix(sqrt(lx * ly), max(lx, ly), 0.45);
	const mat2 LIE = mat2(vec2(0.819, 0.574), vec2(-0.574, 0.819));
	vec2 q = p.xz;
	float ragged = world_patch(q * 1.15) - 0.5 + 0.55 * (world_patch(q * 3.7 + 9.2) - 0.5);
	ragged *= 1.0 - smoothstep(0.15, 0.7, pixel);
	vec2 bent = LIE * (q + (vec2(world_patch(q / 11.0), world_patch(q / 11.0 + 7.7)) - 0.5) * 10.0);
	float flat_ground = 1.0 - smoothstep(0.1, 0.24, field.b);

	// Graded road: its middle stays swept.
	float wander = world_patch(q / 7.5 + 2.0) - 0.5;
	float from_road = field.r + 1.3 * wander + 0.35 * ragged;
	float road = (1.0 - smoothstep(3.9, 4.5, from_road)) * (1.0 - masks.a);
	float off_road = smoothstep(4.0, 5.6, from_road);

	// Sand lies in long sheets, stones are left where the wind scoured it off.
	// Tongues a couple of metres across, so a border stays broken seen from far off.
	float tongue = (world_patch(bent / vec2(3.6, 1.9)) - 0.5) * (1.0 - smoothstep(0.6, 2.2, pixel));
	float sheet = world_patch(bent / vec2(52.0, 13.0)) + 0.07 * tongue;
	float lag = world_patch(bent / vec2(40.0, 15.0) + 31.4) - 0.09 * tongue;
	float open_ground = flat_ground * off_road * (1.0 - max(masks.a, masks.b));
	// A border is as soft as a pixel is long, or it crawls far off.
	float soft = 0.012 + 0.05 * min(max(lx, ly), 3.0);
	float sand = smoothstep(0.578 - soft, 0.578 + soft, sheet + 0.05 * ragged) * open_ground;
	float pave = smoothstep(0.588 - soft, 0.588 + soft, lag + 0.07 * ragged) * open_ground * (1.0 - sand);
	// The same patches without their ragged rim place the stones, so none is sliced.
	float sand_soft = smoothstep(0.55, 0.62, sheet) * open_ground;
	float pave_soft = smoothstep(0.55, 0.63, lag) * open_ground * (1.0 - sand_soft);

	// A wash: pale silt down the middle, a dark cut edge, stony bars beside it.
	float to_water = field.a + 3.0 * (world_patch(q / 8.5 + 4.4) - 0.5) + 0.5 * ragged;
	float shore = min(max(lx, ly), 1.5);
	float silt = (1.0 - smoothstep(1.3 - shore, 1.55 + shore, to_water)) * flat_ground;
	float cut_edge = smoothstep(1.3 - shore, 1.55 + shore, to_water) * (1.0 - smoothstep(1.6, 2.2 + shore, to_water))
			* flat_ground * (1.0 - smoothstep(0.2, 1.0, shore));
	float bar = smoothstep(1.9, 2.5, to_water) * (1.0 - smoothstep(4.5, 6.5, to_water))
			* smoothstep(0.42, 0.50, world_patch(bent / vec2(9.0, 3.5))) * off_road;

	float to_wall = field.g + 1.8 * wander + 0.6 * ragged;
	float talus = 1.0 - smoothstep(1.2, 4.6, to_wall);
	float under_wall = 1.0 - smoothstep(0.2, 1.3, to_wall);

	// Tone changes every few tens of metres, so that speed can be felt.
	float broad = world_patch(bent / 27.0 + 17.0);
	s.ah.rgb *= mix(vec3(0.72, 0.69, 0.70), vec3(1.22, 1.20, 1.14), smoothstep(0.28, 0.72, broad));

	float light = canyon_luma(s.ah.rgb);
	s.ah.rgb = mix(s.ah.rgb, light * vec3(2.0, 1.48, 1.0) + vec3(0.035, 0.022, 0.01), 0.68 * sand);
	s.slope *= 1.0 - 0.8 * sand;
	s.ah.rgb = mix(s.ah.rgb, light * vec3(0.78, 0.60, 0.52), 0.85 * pave);
	s.ah.rgb = mix(s.ah.rgb, light * vec3(1.85, 1.66, 1.40) + vec3(0.03), 0.8 * silt);
	s.slope *= 1.0 - 0.85 * silt;
	// Dry mud and bare rock are the same red country as the sand round them, only paler.
	s.ah.rgb = mix(s.ah.rgb, canyon_luma(s.ah.rgb) * vec3(1.62, 0.98, 0.52), 0.9 * smoothstep(0.0, 0.5, masks.a));
	s.ah.rgb *= mix(vec3(1.0), vec3(1.16, 0.97, 0.78), masks.b);
	s.ah.rgb *= 1.0 - 0.42 * cut_edge - 0.3 * under_wall;
	s.ah.rgb = mix(s.ah.rgb, s.ah.rgb * vec3(0.72, 0.66, 0.66), bar);

	// Wind ripples, in short curved fields where the sand lies loose.
	float ripples = sand * (1.0 - smoothstep(0.04, 0.11, pixel));
	if (ripples > 0.0) {
		ripples *= smoothstep(0.42, 0.68, world_patch(bent / 4.3 + 8.0));
		vec2 across = vec2(0.906, 0.423);
		float phase = dot(bent, across) * TAU / 0.46 + 7.0 * world_patch(q / 2.3) + 2.5 * world_patch(q / 0.71);
		s.slope += vec3(across.x, 0.0, across.y) * cos(phase) * 0.2 * ripples;
		s.ah.rgb *= 1.0 + 0.045 * sin(phase) * ripples;
	}

	// Road: paler where it is graded, two ruts polished by wheels, loose stones ridged at its side.
	s.ah.rgb = mix(s.ah.rgb, canyon_luma(s.ah.rgb) * vec3(1.62, 1.38, 1.12) + vec3(0.025, 0.018, 0.01), 0.6 * road);
	float rut_off = field.r + 0.55 * wander - 1.15;
	float near_rut = 1.0 - smoothstep(0.45, 0.8, abs(rut_off));
	if (near_rut > 0.0) {
		float fine = 1.0 - smoothstep(0.08, 0.4, pixel);
		float rut = 1.0 - smoothstep(0.17, 0.30 + pixel, abs(rut_off));
		float lip = smoothstep(0.24, 0.36, abs(rut_off)) * (1.0 - smoothstep(0.38, 0.56 + pixel, abs(rut_off)));
		vec2 away = vec2(world_deposit_at(p + vec3(2.0, 0.0, 0.0)).r - world_deposit_at(p - vec3(2.0, 0.0, 0.0)).r,
				world_deposit_at(p + vec3(0.0, 0.0, 2.0)).r - world_deposit_at(p - vec3(0.0, 0.0, 2.0)).r);
		away /= max(length(away), 0.001);
		s.ah.rgb *= 1.0 + (0.30 * rut - 0.22 * lip) * road;
		s.slope *= 1.0 - 0.7 * rut * road;
		float wall = smoothstep(0.10, 0.22, abs(rut_off)) * (1.0 - smoothstep(0.26, 0.46, abs(rut_off)));
		s.slope -= vec3(away.x, 0.0, away.y) * sign(rut_off) * wall * 0.55 * fine * road;
	}
	float windrow = smoothstep(3.6, 4.5, from_road) * (1.0 - smoothstep(5.2, 6.6, from_road));

	// Wheels have crossed the open flats: a pair of ruts that winds along a contour.
	float trail = smoothstep(0.50, 0.56, world_patch(q / 53.0 + 5.0)) * flat_ground * off_road * (1.0 - silt);
	if (trail > 0.0) {
		vec3 line = ground_noise(LIE * q / 38.0 + 11.0);
		vec2 climb = transpose(LIE) * line.yz / 38.0;
		float steep = length(climb);
		float off = (line.x - 0.5) / max(steep, 0.004);
		float lane = abs(off) - 0.82;
		float seen = trail * smoothstep(0.006, 0.011, steep) * (1.0 - smoothstep(0.16, 0.6, pixel));
		if (seen > 0.0 && abs(lane) < 0.6) {
			float rut = 1.0 - smoothstep(0.14, 0.22 + pixel, abs(lane));
			float lip = smoothstep(0.19, 0.27, abs(lane)) * (1.0 - smoothstep(0.28, 0.44 + pixel, abs(lane)));
			float chunk = 0.7 + 0.6 * world_patch(q * 6.3);
			s.ah.rgb *= 1.0 + (0.22 * lip - 0.30 * rut * chunk) * seen;
			float wall = smoothstep(0.08, 0.17, abs(lane)) * (1.0 - smoothstep(0.2, 0.34, abs(lane)));
			vec2 side = climb / max(steep, 0.004) * sign(off) * sign(lane);
			s.slope -= vec3(side.x, 0.0, side.y) * wall * 0.6 * seen;
		}
	}

	// Bare rock shows as plates: a broken rim, sand blown over it and joints across.
	float plate = masks.b * (1.0 - road) * (1.0 - silt);
	if (plate > 0.05) {
		float chip = plate + 0.5 * (world_patch(q / 0.62 + 3.1) - 0.5) * (1.0 - smoothstep(0.1, 0.5, pixel));
		float rim = smoothstep(0.16, 0.3, chip) * (1.0 - smoothstep(0.36, 0.56, chip));
		s.ah.rgb *= 1.0 - 0.36 * rim * (1.0 - smoothstep(0.15, 0.8, pixel));
		float within = smoothstep(0.36, 0.56, chip) * (1.0 - smoothstep(0.05, 0.28, pixel));
		if (within > 0.0) {
			// Sandstone parts along straight joints into blocks; a stretch here and there has healed.
			vec2 kink = vec2(world_patch(q * 1.9), world_patch(q * 1.9 + 17.0)) - 0.5;
			float joint = canyon_joints((LIE * q + 0.22 * kink) / vec2(2.4, 1.35));
			float open_joint = smoothstep(0.3, 0.55, world_patch(q / 2.1 + 23.0));
			s.ah.rgb *= 1.0 - 0.38 * within * open_joint * (1.0 - smoothstep(0.015, 0.035 + pixel, joint));
		}
	}

	// Loose stones in two sizes. Anything bigger is left to real rocks: painted flat, it reads as a hole.
	// Stray stones lie past the edge of a pavement, out on the sand.
	float stray = smoothstep(0.47, 0.57, lag) * open_ground * (1.0 - pave_soft);
	float swept = (1.0 - 0.9 * road) * (1.0 - 0.8 * sand_soft * (1.0 - stray)) * (1.0 - 0.9 * silt) * (1.0 - masks.a);
	// Stones gather: thick in one place, hardly any a metre away.
	swept *= mix(1.0, smoothstep(0.42, 0.68, world_patch(bent / 1.9 + 23.0)) * 2.5, 1.0 - smoothstep(0.2, 0.7, pixel));
	canyon_stones(s, q, 0.52, (0.14 + 0.2 * stray + 0.62 * pave_soft + 0.6 * talus + 0.55 * windrow + 0.5 * bar) * swept, pixel, 19.0, 1.1);
	canyon_stones(s, q, 0.15, (0.09 + 0.5 * pave_soft + 0.3 * talus + 0.3 * windrow) * (1.0 - 0.7 * sand_soft) * (1.0 - 0.55 * road), pixel, 57.0, 0.9);
}

#endif
