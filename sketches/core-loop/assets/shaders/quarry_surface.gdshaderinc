#include "res://assets/shaders/surface_wear.gdshaderinc"
// The beds a mine cuts through, floor to rim, in bench heights above the floor. They lie flat, so every bench
// face shows its own, and what fell off it below has the same colour.
const float QUARRY_FOOT[11] = { 7.0, 6.55, 5.5, 5.0, 4.28, 4.0, 3.18, 2.16, 2.0, 1.12, 0.30 };
const vec3 QUARRY_BED[12] = {
	vec3(0.470, 0.412, 0.340), vec3(0.300, 0.158, 0.122), vec3(0.437, 0.345, 0.225), vec3(0.330, 0.205, 0.148),
	vec3(0.262, 0.120, 0.100), vec3(0.500, 0.470, 0.415), vec3(0.430, 0.312, 0.172), vec3(0.205, 0.187, 0.242),
	vec3(0.512, 0.492, 0.450), vec3(0.392, 0.318, 0.212), vec3(0.500, 0.494, 0.468), vec3(0.205, 0.285, 0.262)
};

vec3 quarry_tone(vec3 p, float cut) {
	float side = dot(p.xz, vec2(0.71, -0.70));
	float tear = world_patch(vec2(side / 5.6, p.y / 2.3));
	float sag = world_patch(p.xz / 74.0) - 0.5;
	float h = p.y + 2.2 * sag + 1.1 * (tear - 0.5);
	float level = (h - world_excavation.x) / world_excavation.z;
	vec3 bed = QUARRY_BED[0];
	for (int i = 0; i < 11; i++) {
		bed = mix(QUARRY_BED[i + 1], bed, smoothstep(-0.018, 0.018, level - QUARRY_FOOT[i]));
	}
	// Thin partings inside a bed, long along the wall and a hand to a metre high.
	float parting = world_patch(vec2(h / 1.3, side / 61.0)) + 0.5 * world_patch(vec2(h / 0.43 + 7.0, side / 23.0));
	return bed * (0.80 + 0.30 * parting) * (1.12 - 0.41 * cut);
}

Surface quarry_rock(vec3 p, vec3 n, float cover, float wet, vec3 shore) {
	vec3 facet = world_facet(p, n);
	vec3 w = max(pow(abs(facet), vec3(8.0)) - 0.001, vec3(0.0));
	w /= dot(w, vec3(1.0));
	float h = p.y + dot(p.xz, vec2(-0.012, 0.006));
	vec2 along = vec2(p.x - p.z, h);
	float fracture = world_patch(along * vec2(0.19, 0.38));
	float seam = world_patch(along * vec2(0.027, 0.054)) * 0.72 + 0.28 * fracture;
	float plane = 0.35 * h + p.x * 0.43 - p.z * 0.64 + 6.0 * (world_patch(p.xz * 0.025) - 0.5);
	float split = abs(plane - 1.9 * fracture - 125.0 * round(plane / 125.0));
	float fault = 1.0 - smoothstep(0.21, 1.45, split);
	vec3 q = vec3(p.x, -h, p.z);
	vec2 shear = vec2(world_patch(along * 0.047), world_patch(along * 0.065 + 5.3)) - 0.5;
	q.xz += 0.35 * vec2(fracture, seam) + 4.5 * shear;
	q.y += 2.4 * (shear.y - shear.x);
	vec3 dx = dFdx(q);
	vec3 dy = dFdy(q);
	float pixel = max(length(dx), length(dy));
	float lift = (p.y - world_excavation.x) / world_excavation.z;
	float bench = floor(lift + 0.17 * (fracture - 0.5));
	float terraced = 1.0 - smoothstep(-2.0, 1.0, p.y);
	bench = min(bench, floor(-world_excavation.x / world_excavation.z));
	vec3 offset = vec3(world_grain(vec2(bench, 8.3)), 0.0, world_grain(vec2(bench, 2.7))) * 28.0;
	// The one of the two that shows more is read first, and the other only if it shows.
	float crushed = max(seam, fault);
	bool whole = crushed < 0.5;
	WorldScan face_rock = world_stone(whole ? world_beds.y : world_beds.z, whole ? q + offset : q - offset, dx, dy, w,
			whole ? 16.28 : 6.8, whole ? fracture : 1.0 - fracture);
	vec3 strata_tone = vec3(0.294, 0.204, 0.125);
	vec3 breccia_tone = vec3(0.294, 0.165, 0.110);
	face_rock.ah.rgb /= whole ? strata_tone : breccia_tone;
	float share = min(crushed, 1.0 - crushed);
	if (world_over_shows(face_rock, share)) {
		WorldScan other = world_stone(whole ? world_beds.z : world_beds.y, whole ? q - offset : q + offset, dx, dy, w,
				whole ? 6.8 : 16.28, whole ? 1.0 - fracture : fracture);
		other.ah.rgb /= whole ? breccia_tone : strata_tone;
		face_rock = world_blend(face_rock, other, share);
	}
	face_rock.ah.rgb *= 1.0 - 0.42 * fault;
	face_rock.ah.rgb *= quarry_tone(shore, smoothstep(0.28, 0.76, seam));
	float value = dot(face_rock.ah.rgb, vec3(0.23, 0.68, 0.09));
	face_rock.ah.rgb = mix(face_rock.ah.rgb, vec3(value), 0.16);

	// Half-round drill scars run down from the top of each blast.
	vec2 line = abs(facet.x) > abs(facet.z) ? p.zy : p.xy;
	float drill = (line.x + 0.036 * line.y + offset.x) / 2.7;
	float bore = floor(drill);
	vec2 key = vec2(bore, bench);
	float centre = 0.33 + 0.34 * world_grain(key);
	float dist = (fract(drill) - centre) * 2.7;
	float depth = world_grain(key + 7.23);
	float trace = 1.0 - smoothstep(0.033, 0.117 + pixel, abs(dist));
	trace *= smoothstep(0.3, 0.72, depth + 0.34 * fract(lift) - 0.31 * face_rock.ah.a);
	trace *= (1.0 - smoothstep(0.04, 0.18, pixel)) * (1.0 - smoothstep(0.32, 0.79, facet.y));
	face_rock.slope -= (abs(facet.x) > abs(facet.z) ? WORLD_Z : WORLD_X) * dist * 9.0 * trace;
	face_rock.ah.rgb *= 1.0 - 0.53 * trace;
	float lip = fract(lift + 0.076 * (fracture - 0.5));
	float broken = smoothstep(0.83, 0.98, lip + 0.11 * (face_rock.ah.a - 0.5));
	face_rock.ah.rgb *= 1.0 - 0.43 * broken * terraced;
	float dust = cover * smoothstep(0.66, 0.96, facet.y);
	if (world_over_shows(face_rock, dust)) {
		WorldScan spoil = world_flat(world_floor_layers.y, p.xz, dx.xz, dy.xz, 2.0);
		face_rock = world_blend(face_rock, spoil, dust);
	}
	return world_finish(face_rock, shore, n, pixel, wet);
}

Surface quarry_ground(vec3 p, vec3 n, vec4 masks, vec4 field, float wet) {
	vec2 dx = dFdx(p.xz);
	vec2 dy = dFdy(p.xz);
	float pixel = max(length(dx), length(dy));
	float fan = world_patch(p.xz * vec2(0.12, 0.07));
	float grit = world_patch(p.xz * 0.93);
	float apron = world_patch((p.xz + 2.0 * fan) * 0.049);
	float foot = 1.0 - smoothstep(1.5, 4.0 + 18.0 * apron * apron, field.g + grit - 1.3 * fan);
	float berm = smoothstep(4.1, 5.9, field.r) * (1.0 - smoothstep(6.1, 8.6, field.r + grit));
	float waste = smoothstep(0.07, 0.22, world_deposit_at(p + vec3(fan - 0.5, 0.0, grit - 0.5) * 11.0).b);
	float slide = 1.0 - smoothstep(2.0, 6.0, field.a);
	float stones = max(max(foot, 0.82 * waste), max(berm, slide)) * (0.41 + 0.31 * grit + 0.45 * fan);
	vec3 tone = quarry_tone(p, smoothstep(0.24, 0.84, fan));
	WorldScan dirt = world_scatter(world_floor_layers.x, p.xz, dx, dy, 2.0);
	vec3 fines = vec3(0.399, 0.391, 0.376);
	vec3 dust = mix(tone, fines, 0.27 + 0.48 * waste);
	dust *= 1.0 - 0.52 * foot - 0.22 * berm;
	dirt.ah.rgb *= dust / vec3(0.075, 0.051, 0.035) * 0.85;
	if (stones > 0.0 && world_over_shows(dirt, stones + 0.38 * (1.0 - dirt.ah.a))) {
		WorldScan rubble = world_scatter(world_floor_layers.z, p.xz, dx, dy, 3.7);
		vec3 spill = quarry_tone(p + WORLD_Y * world_excavation.z * 0.54 * foot, fan);
		spill = mix(spill, fines, 0.59 * waste * (1.0 - foot));
		rubble.ah.rgb *= spill / vec3(0.18, 0.161, 0.125) * (0.86 - 0.42 * foot - 0.27 * berm);
		dirt = world_blend(dirt, rubble, stones + 0.38 * (rubble.ah.a - dirt.ah.a));
	}
	float road = masks.r * (1.0 - 0.32 * berm);
	if (road > 0.0 && world_over_shows(dirt, road + 0.41 * (1.0 - dirt.ah.a))) {
		WorldScan tyre = world_scatter(world_floor_layers.y, p.xz, dx, dy, 2.0);
		float rut = abs(field.r - 3.1 + 0.23 * (fan - 0.5));
		float tread = (1.0 - smoothstep(0.41, 0.79 + pixel, rut)) * world_ruts_at(p);
		float rail = 1.0 - smoothstep(0.064, 0.171 + 0.46 * pixel, abs(field.r - 0.82));
		// Read from the map's small copy, the fall comes on over several metres, and the ruts fade in with it.
		float steep = smoothstep(0.04, 0.24, textureLod(world_deposits, (p.xz * 0.5 + 400.5) / 801.0, 3.0).b);
		rail *= (1.0 - smoothstep(0.10, 0.29, pixel)) * steep;
		tyre.ah.rgb *= mix(vec3(0.448, 0.445, 0.437), tone, 0.19) / vec3(0.243, 0.184, 0.125);
		tyre.ah.rgb *= (1.0 - 0.48 * tread - 0.63 * rail) * (0.96 + grit * 0.26);
		tyre.slope *= 1.0 - 0.58 * tread;
		tyre.roughness = mix(tyre.roughness, 0.41, rail);
		dirt = world_blend(dirt, tyre, road + 0.41 * (tyre.ah.a - dirt.ah.a));
	}
	dirt.ah.rgb *= 0.85 + 0.31 * fan;
	return world_finish(dirt, p, n, pixel, wet);
}

// What years of work leave on an open bench floor: the long scrapes of a blade, trodden pale ground beside ground where
// the dust lies deeper, and broken stone in drifts. bare: 1 where nobody drives, a quarter on a road, 0 on a fall.
// drift, clod and tongue: -0.5 to 0.5, patches of 6 by 6, 1.4 by 1.4 and 4 by 20 metres that the ground has worked out
// already. They are all that is left of this from some thirty metres on, where a pixel is over 4 centimetres wide (thin).
// This floor fills the picture on small graphics chips: near, a pixel reads the tile once at most, and for no noise.
void quarry_wear(inout Surface s, vec3 p, float pixel, float thin, float drift, float clod, float tongue, float bare) {
	if (bare <= 0.0) { return; }
	float trodden = (0.55 * drift + 0.30 * clod + 0.45 * tongue) * bare;
	s.albedo *= 1.0 + 0.46 * trodden;
	s.albedo = mix(s.albedo, s.albedo * vec3(1.05, 0.99, 0.90), clamp(-2.6 * trodden, 0.0, 1.0));
	s.roughness -= 0.10 * max(trodden, 0.0);

	// The blade went where drift is low and pushed the stones to where it is high.
	float stony = step(0.0, drift);
	float worn = mix(smoothstep(0.03, 0.15, -drift), smoothstep(0.06, 0.24, drift), stony);
	worn *= bare * (1.0 - smoothstep(0.12, 0.26, pixel)) * (1.0 - smoothstep(0.022, 0.042, thin));
	if (worn <= 0.0) { return; }
	const mat2 blade = mat2(vec2(0.34, 0.94), vec2(-0.94, 0.34));
	float metres = mix(8.7, 3.1, stony);
	vec2 at = mix(blade * p.xz, p.xz, stony);
	// The tile is 512 pixels wide. Filtered one way: a graded, slanted read costs several times as much.
	vec4 mid = textureLod(wear_fields, at / metres, log2(pixel * 512.0 / metres) - 0.5);
	s.albedo *= 1.0 + 0.46 * (mid.z - 0.5) * worn * (1.0 - stony);

	// Broken stone: each flake a fragment of 5 to 30 centimetres, with its own shade and lean, in a rim of shadow.
	float part = 0.20 * worn * stony;
	float soft = clamp(1.2 * pixel, 0.02, 0.25);
	float chip = wear_share(mid.w, part, soft);
	float foot = wear_share(mid.w, 1.7 * part, soft) * (1.0 - chip);
	s.albedo *= (1.0 - 0.52 * foot) * mix(1.0, 0.84 + 0.66 * mid.x, chip);
	s.occlusion *= 1.0 - 0.25 * foot;
	s.normal = normalize(s.normal + vec3(mid.x - 0.5, 0.0, mid.y - 0.5) * 0.7 * chip);
}
