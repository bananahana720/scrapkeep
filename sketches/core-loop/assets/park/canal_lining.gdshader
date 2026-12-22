shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The dry canal's lining, on the paint the dam dressing lays over the ground: World 1's concrete
// (world_concrete.gdshaderinc) cut into cast slabs with filled joints. Slabs keep their own tone, some are
// cracked, a few have slipped out of the side slopes and show the soil behind, silt lies where water stood
// longest and runs stain the sides. All of it is in world metres and none of it is geometry, so the ball
// still rolls on the ground. The vertex colour is the dressing's: its tones, flood line and painted marks
// come through.

#include "res://assets/shaders/world_concrete.gdshaderinc"

// The centreline of the canal, and how far from it the racing floor reaches; no slab is lost inside that.
uniform float canal_x = 128.0;
uniform float floor_half = 10.0;
// How far over the floor the old flood stood (the dam dressing's FLOOD_LINE_M).
const float FLOOD_LINE_M = 3.85;
// The canal floor's height every 8 m along x = canal_x from z = -472, from the park_dam bake.
const float FLOOR_Y[89] = {
		158.9, 158.4, 158.0, 157.5, 157.1, 155.5, 152.9, 150.4, 147.8, 145.3, 142.7, 140.1,
		137.7, 137.3, 136.9, 136.5, 136.1, 135.7, 135.2, 134.8, 134.4, 134.0, 133.6, 133.2,
		132.8, 132.4, 132.0, 131.6, 129.8, 128.1, 126.3, 124.5, 122.7, 121.3, 120.9, 120.5,
		120.1, 119.8, 119.4, 119.0, 118.6, 118.3, 117.9, 117.5, 117.2, 115.2, 113.2, 111.3,
		109.7, 109.3, 109.0, 108.6, 108.3, 107.9, 107.6, 107.2, 106.9, 106.5, 106.2, 105.8,
		105.5, 105.1, 104.8, 104.4, 104.1, 102.2, 100.2, 98.3, 96.8, 96.4, 96.1, 95.8,
		95.5, 95.1, 94.8, 94.5, 94.2, 93.9, 93.6, 93.2, 92.9, 93.0, 94.0, 94.3,
		92.2, 90.1, 88.0, 87.5, 84.0 };
// The painted depth gauges: which side, where along the canal, and the floor's height there (the park_dam bake).
const vec3 GAUGES[3] = { vec3(1.0, -420.0, 151.6), vec3(-1.0, -300.0, 133.8), vec3(1.0, -180.0, 120.0) };
// Across the canal, along it.
const vec2 SLAB = vec2(4.0, 5.0);

varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

// Stones bedded in soil, one to a cell of `bed` in the share of cells above `bare`: how much of the point a
// stone covers, and its shade: on a wall its upper half catches the sky, on a slope its crown does.
vec2 canal_stone(vec2 bed, bool steep, float bare) {
	bed += 0.9 * (vec2(world_patch(bed * 1.7), world_patch(bed * 1.7 + 7.0)) - 0.5);
	vec2 nest = floor(bed);
	vec2 off = fract(bed) - 0.5 - 0.3 * (vec2(world_grain(nest + 3.0), world_grain(nest + 8.0)) - 0.5);
	float radius = step(bare, world_grain(nest + 13.0)) * (0.2 + 0.3 * world_grain(nest + 5.0));
	float cover = 1.0 - smoothstep(radius - 0.1, radius, length(off) + 0.25 * (world_patch(bed * 4.0) - 0.5));
	float lit = clamp(steep ? 0.5 + 1.4 * off.x : 1.0 - 1.6 * length(off), 0.0, 1.0);
	return vec2(cover * step(0.01, radius), (0.55 + 0.8 * lit) * (0.75 + 0.5 * world_grain(nest + 1.0)));
}

float floor_height(float z) {
	float t = clamp((z + 472.0) / 8.0, 0.0, 87.999);
	return mix(FLOOR_Y[int(t)], FLOOR_Y[int(t) + 1], fract(t));
}

void fragment() {
	// No chase cutaway: this lies on the ground, so it can never stand between the camera and the ball.
	vec3 n = normalize(world_normal);
	// A lining is cast on its own slope: the floor is measured from above, a steep side up its height.
	bool steep = n.y < 0.78;
	bool side_wall = abs(n.x) > abs(n.z);
	vec2 face = steep ? vec2(world.y, side_wall ? world.z : world.x) : vec2(world.x - canal_x + 0.5 * SLAB.x, world.z);
	// Scaled so the pour's own blocks (15 by 4) end on slab joints.
	Pour s = world_concrete(vec3(face.x * 1.25, 0.0, face.y * 0.8), vec3(0.0, 1.0, 0.0));
	float pixel = max(max(length(dFdx(world)), length(dFdy(world))), 0.002);
	float grain = clamp(dot(s.albedo, vec3(0.2126, 0.7152, 0.0722)) / 0.40, 0.55, 1.35);
	// The pour's small relief, laid back onto the slope.
	vec3 relief = s.normal - vec3(0.0, 1.0, 0.0);
	if (steep) {
		relief = side_wall ? vec3(0.0, relief.x, relief.z) : vec3(relief.z, relief.x, 0.0);
	}

	float high = max(COLOR.r, max(COLOR.g, COLOR.b));
	float sat = (high - min(COLOR.r, min(COLOR.g, COLOR.b))) / max(high, 0.001);
	float plain = 1.0 - smoothstep(0.22, 0.45, sat);
	float lum = dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722));
	// The dressing paints its flood line, old runs and facet by facet tones as hard-edged shapes. Its concrete is
	// one pour here, keeping only a little of its tone: the tide and the runs below are drawn soft, as water
	// leaves them.
	if ((sat > 0.55 && COLOR.r < 0.35 && COLOR.b > 0.12 * COLOR.r) || (sat < 0.5 && lum < 0.12 && abs(world.x - canal_x) > 0.8)) {
		plain = 1.0;
		lum = 0.3;
	}
	float tone = mix(1.0, clamp(lum / 0.30, 0.6, 1.4), 0.12);
	vec3 albedo = mix(COLOR.rgb, concrete_cream * tone, plain * 0.94) * mix(1.0, grain, 0.9);
	float roughness = s.roughness;
	vec3 normal = n + relief;
	float occlusion = 1.0;

	// The floor is pale grey-brown pour, a shade darker than the sides above the old water.
	float off_centre = abs(world.x - canal_x);
	float above = world.y - floor_height(world.z);
	float floor_face = smoothstep(0.86, 0.95, n.y) * plain;
	vec3 pale = concrete_cream * vec3(0.84, 0.79, 0.70) * mix(1.0, grain, 0.9);
	albedo = mix(albedo, pale, floor_face * 0.88);

	vec2 at = face / SLAB;
	vec2 cell = floor(at);
	vec2 in_m = fract(at) * SLAB;
	vec2 from_joint = min(in_m, SLAB - in_m);
	float own = world_grain(cell + (steep ? 141.0 : 41.0));
	float other = world_grain(cell.yx + 7.0);
	albedo *= mix(1.0, 0.87 + 0.26 * own, plain);
	// Slabs have settled: each catches the light a little differently.
	normal.x += 0.09 * (own - 0.5);
	normal.z += 0.09 * (other - 0.5);

	// Soil behind a slab that has slid out of a side slope.
	float ragged = world_patch(face * 1.6) - 0.5 + 0.4 * (world_patch(face * 5.0) - 0.5);
	float inside = min(from_joint.x, from_joint.y) - 0.12 - 0.9 * max(ragged, -0.1);
	// Only off a slope: on the flat a missing slab reads as a sticker.
	bool lost = plain > 0.5 && lum > 0.12 && other > 0.965 && abs(world.x - canal_x) > floor_half && n.y < 0.93;
	float hole = lost ? clamp(inside / pixel + 0.5, 0.0, 1.0) : 0.0;

	// Joints: a dark sealed gap between two worn arrises.
	float gap = max(concrete_line(from_joint.x, 0.09, pixel), concrete_line(from_joint.y, 0.09, pixel));
	float arris = max(concrete_line(abs(from_joint.x - 0.11), 0.09, pixel), concrete_line(abs(from_joint.y - 0.11), 0.09, pixel));
	albedo *= 1.0 + 0.12 * arris * plain;
	// Some joints have held their seal and some have opened.
	float opened = 0.55 + 0.45 * world_patch(face * 0.35 + 3.0);
	albedo *= 1.0 - mix(0.3, steep ? 0.5 : 0.62, plain) * gap * opened;
	// Arrises broken off along a stretch of joint, showing the paler stone inside.
	float spall = smoothstep(0.68, 0.76, world_patch(face * 0.9 + 3.0));
	float broken = spall * (1.0 - smoothstep(0.06, 0.16, min(from_joint.x, from_joint.y) + 0.12 * ragged)) * (1.0 - gap);
	albedo = mix(albedo, albedo * vec3(0.78, 0.74, 0.68) * (0.7 + 0.6 * world_patch(face * 14.0)), broken * plain);
	occlusion *= 1.0 - 0.3 * gap;

	// Cracked slabs, a wandering line from one edge to the other.
	if (own > 0.8) {
		float wander = 0.55 * (world_patch(face * 1.1) - 0.5) + 0.16 * (world_patch(face * 6.0) - 0.5);
		bool across = other > 0.5;
		vec2 m = across ? in_m.yx : in_m;
		vec2 size = across ? SLAB.yx : SLAB;
		float line = size.x * (0.25 + 0.5 * world_grain(cell + 3.0)) + (world_grain(cell + 9.0) - 0.5) * 0.7 * (m.y - size.y * 0.5) + wander;
		float crack = concrete_line(abs(m.x - line), 0.035, pixel);
		albedo *= 1.0 - 0.55 * crack;
		normal.x += 0.4 * crack * sign(m.x - line);
	}

	// The holes the forms' tie rods left up the sides, in a loose grid; a few weep rust.
	if (steep && plain > 0.5) {
		vec2 pitch = vec2(1.7, 2.2);
		vec2 tie = face / pitch + vec2(0.17, 0.31);
		// This cell and the one above, whose weep hangs into it.
		for (int i = 0; i < 2; i++) {
			vec2 at_cell = floor(tie) + vec2(float(i), 0.0);
			float pick = world_grain(at_cell + 61.0);
			vec2 jitter = vec2(world_grain(at_cell + 5.0), world_grain(at_cell + 29.0)) - 0.5;
			// x is down the wall's height here, as face is: up, then along.
			vec2 from = (tie - at_cell - 0.5 - 0.22 * jitter) * pitch;
			float punched = step(0.18, pick);
			float weeps = step(0.86, pick);
			float hole_cover = 1.0 - smoothstep(0.06 - pixel, 0.06 + pixel, length(from));
			float rim = concrete_line(abs(length(from) - 0.095), 0.035, pixel);
			albedo *= 1.0 - punched * (0.7 * hole_cover - 0.12 * rim);
			float below = -from.x;
			float weep = weeps * step(0.0, below) * (1.0 - smoothstep(0.2, 0.5 + 1.4 * world_grain(at_cell + 3.0), below));
			weep *= concrete_line(abs(from.y + 0.04 * (world_patch(vec2(below * 3.0, at_cell.y)) - 0.5)), 0.07 + 0.05 * below, pixel);
			albedo = mix(albedo, vec3(0.17, 0.075, 0.035), 0.75 * weep);
			occlusion *= 1.0 - 0.5 * punched * hole_cover;
		}
	}

	// Stains a puddle leaves: a tide ring around a paler middle.
	float pool = world_patch(face / 6.5 + 11.0) + 0.18 * (world_patch(face * 0.8) - 0.5);
	float ring = 1.0 - smoothstep(0.0, 0.03, abs(pool - 0.68));
	float flat_ground = smoothstep(0.93, 0.99, n.y);
	albedo *= 1.0 - flat_ground * plain * (0.13 * ring + 0.05 * step(0.68, pool));
	// The track the ball and the pigs have polished either side of the drain, and the scuffs they leave.
	float wander = world_patch(vec2(world.z / 17.0, 3.0)) - 0.5;
	float track = smoothstep(1.0, 2.6, off_centre) * (1.0 - smoothstep(6.0, 9.0, off_centre + 3.0 * wander)) * floor_face;
	albedo = mix(albedo, albedo * vec3(1.17, 1.19, 1.22), track);
	roughness = mix(roughness, 0.45, track * 0.85);
	float scuff = 0.0;
	for (int i = 0; i < 4; i++) {
		float side = i < 2 ? -1.0 : 1.0;
		float lane = side * (i % 2 == 0 ? 3.1 : 6.2) + 3.4 * (world_patch(vec2(world.z / 9.0, float(i) * 7.0)) - 0.5);
		float here = smoothstep(0.6, 0.78, world_patch(vec2(world.z / 5.0, float(i) * 13.0 + 1.0)));
		float tread = 0.55 + 0.45 * step(0.35, world_patch(vec2(world.z * 4.0, float(i))));
		scuff = max(scuff, concrete_line(abs(world.x - canal_x - lane), 0.2, pixel) * here * tread);
	}
	albedo *= 1.0 - 0.34 * scuff * floor_face;
	// Red sand blown against the sides in fans, and caught in the joints. Close by, its edge breaks into grains.
	float fan = smoothstep(0.4, 0.8, world_patch(vec2(world.z / 8.0, sign(world.x - canal_x) * 5.0)));
	float ripple = world_patch(world.xz * 0.9) - 0.5;
	float edge = 13.4 - 3.4 * fan + 1.6 * ripple;
	float sand = smoothstep(edge - 1.0, edge + 1.8, off_centre) * (1.0 - smoothstep(0.5 + fan, 1.1 + 1.4 * fan, above + 0.4 * ripple));
	float caught = (1.0 - smoothstep(0.06, 0.45, min(from_joint.x, from_joint.y))) * smoothstep(0.48, 0.7, world_patch(face / 4.0 + 8.0));
	sand = max(sand, 0.6 * caught * floor_face * (1.0 - 0.8 * track));
	float thin = smoothstep(0.62, 0.86, world_patch(face / vec2(7.0, 13.0)) + 0.3 * ripple) * floor_face * (1.0 - track);
	sand = max(sand * smoothstep(0.7, 0.86, n.y), thin * 0.55) * plain;
	// Wind leaves it in tongues with bare concrete between, not as one even coat.
	float tongue = smoothstep(0.25, 0.6, world_patch(vec2(world.z * 0.22, off_centre * 0.9 + world.z * 0.09)) + 0.25 * fan);
	sand *= 0.12 + 0.88 * tongue;
	float fine = 1.0 - smoothstep(0.02, 0.12, pixel);
	float grains = world_patch(face * 9.0) * 0.6 + world_patch(face * 31.0) * 0.4;
	// Thin at its reach, where grains lie apart, and a solid drift at the toe.
	sand = mix(sand, smoothstep(0.1, 0.9, sand + 0.6 * (grains - 0.5)), fine * smoothstep(0.05, 0.5, sand));
	vec3 red = vec3(0.39, 0.255, 0.165) * (0.82 + 0.36 * world_patch(face * 6.0)) * (1.0 + 0.5 * fine * (world_patch(face * 24.0 + 5.0) - 0.5));
	albedo = mix(albedo, red, sand * 0.85);
	roughness = mix(roughness, 0.98, sand);
	// The last water's mark, dry, a little way up the sides: the foot below it is a shade darker, and its edge
	// shows only in stretches. A hard unbroken line there reads as a pipe.
	float side_foot = smoothstep(10.0, 11.5, off_centre) * step(-0.3, above) * plain * (1.0 - sand);
	float line_at = 0.42 + 0.09 * (world_patch(vec2(world.z * 0.7, 2.0)) - 0.5) + 0.05 * (world_patch(world.xz * 3.0) - 0.5);
	float held = smoothstep(0.35, 0.7, world_patch(vec2(world.z * 0.23, 9.0)));
	albedo *= 1.0 - side_foot * (0.12 * (1.0 - smoothstep(line_at - 0.14, line_at, above)) + 0.16 * held * concrete_line(abs(above - line_at), 0.08, pixel));
	// The old flood's rust tide: a ragged top edge, fading downward, drawn out into drips.
	float wet_side = smoothstep(9.0, 11.0, off_centre) * (1.0 - smoothstep(0.86, 0.96, n.y));
	float drip = world_patch(vec2(world.z * 2.3, 17.0));
	float under = FLOOD_LINE_M + 0.22 * (world_patch(vec2(world.z * 0.6, 8.0)) - 0.5) + 0.09 * (world_patch(vec2(world.z * 4.0, above * 3.0)) - 0.5) - above;
	float reach = 0.35 + 1.9 * smoothstep(0.55, 0.85, drip);
	float tide = smoothstep(-0.04, 0.04, under) * (1.0 - smoothstep(0.1, reach, under));
	tide *= 0.55 + 0.45 * smoothstep(0.3, 0.7, world_patch(face * vec2(1.7, 0.5)) * 0.7 + world_patch(face * 5.0) * 0.4);
	albedo = mix(albedo, vec3(0.20, 0.095, 0.048) * grain, 0.72 * tide * wet_side * plain);
	albedo *= 1.0 - 0.16 * smoothstep(0.0, 0.5, under) * wet_side * plain;

	// Runs down the side slopes.
	float side = 1.0 - smoothstep(0.88, 0.97, n.y);
	float run = smoothstep(0.58, 0.82, world_patch(vec2(world.z * 1.3, world.x * 0.06)) * 0.65 + world_patch(vec2(world.z * 0.21, 4.0)) * 0.5);
	albedo = mix(albedo, albedo * vec3(0.52, 0.46, 0.38), side * run * 0.85);

	if (hole > 0.0) {
		// Packed earth and gravel behind the lining.
		float near = 1.0 - smoothstep(0.02, 0.1, pixel);
		float grit = world_patch(face * 23.0);
		vec3 soil = vec3(0.13, 0.082, 0.048) * (0.65 + 0.7 * world_patch(face * 1.4));
		vec2 small = canal_stone(face * 7.0, steep, 0.45);
		soil = mix(soil, vec3(0.21, 0.155, 0.105) * small.y, small.x * near);
		vec2 big = canal_stone(face * 2.6 + 19.0, steep, 0.65);
		soil = mix(soil, vec3(0.27, 0.215, 0.155) * big.y, big.x * near);
		soil *= 1.0 + 0.5 * (grit - 0.5) * near;
		// The slab's thickness shades the earth along its edges.
		soil *= 0.4 + 0.6 * smoothstep(0.0, 0.3, inside);
		albedo = mix(albedo, soil, hole);
		roughness = mix(roughness, 0.98, hole);
		normal = mix(normal, n + (grit - 0.5) * vec3(0.7, 0.0, 0.7), hole);
		occlusion = mix(occlusion, 0.75, hole);
	}

	// Depth gauges bolted up the walls: a metre to each block of five black teeth and one red mark.
	if (steep && side_wall) {
		for (int i = 0; i < 3; i++) {
			vec3 gauge = GAUGES[i];
			float aside = world.z - gauge.y;
			float up = world.y - gauge.z;
			if (abs(aside) > 0.75 || up < 0.2 || up > 9.0 || sign(world.x - canal_x) != gauge.x) {
				continue;
			}
			float on = 1.0 - smoothstep(0.45, 0.45 + pixel, abs(aside));
			float sharp = 1.0 - smoothstep(0.04, 0.14, pixel);
			float teeth = step(aside, 0.0) * step(0.5, fract(up * 5.0)) * step(-0.35, aside);
			float mark = step(0.05, aside) * step(aside, 0.35) * step(fract(up), 0.18);
			vec3 enamel = vec3(0.62, 0.60, 0.53) * mix(1.0, grain, 0.6);
			enamel = mix(enamel, enamel * vec3(0.5, 0.33, 0.2), smoothstep(0.58, 0.8, world_patch(face * 2.6 + 31.0)));
			vec3 plate = mix(enamel, vec3(0.02), teeth * sharp);
			plate = mix(plate, vec3(0.28, 0.025, 0.012), mark * sharp);
			plate = mix(plate * mix(0.82, 1.0, sharp), vec3(0.09, 0.055, 0.035), smoothstep(0.38, 0.38 + pixel, abs(aside)));
			albedo = mix(albedo, plate, on);
			// The dirt caught along its edges.
			albedo *= 1.0 - 0.3 * step(0.45, abs(aside)) * (1.0 - smoothstep(0.45, 0.58, abs(aside)));
			roughness = mix(roughness, 0.55, on);
			normal = mix(normal, n, on);
			occlusion = mix(occlusion, 1.0, on);
		}
	}

	// The centre drain the dressing paints: an iron grating in a pale concrete frame, silted up in stretches.
	if (lum < 0.05 && off_centre < 0.8 && n.y > 0.75) {
		float frame = smoothstep(0.38, 0.38 + pixel, off_centre);
		float slat = mix(0.55, step(fract(world.z / 0.34), 0.55), 1.0 - smoothstep(0.04, 0.12, pixel));
		vec3 iron = vec3(0.085, 0.055, 0.037) * (0.6 + 0.8 * world_patch(vec2(world.x * 6.0, world.z * 0.7)));
		vec3 grate = mix(vec3(0.025, 0.021, 0.018), iron, slat);
		vec3 kerb = concrete_cream * 0.5 * grain;
		float silted = smoothstep(0.52, 0.72, world_patch(vec2(world.z * 0.09, 2.0)) + 0.3 * (world_patch(world.xz * 2.5) - 0.5));
		vec3 silt = vec3(0.24, 0.175, 0.11) * (0.8 + 0.4 * world_patch(world.xz * 7.0));
		albedo = mix(mix(grate, kerb, frame), silt, silted * 0.85);
		roughness = mix(0.6, 0.95, max(frame, silted));
		normal = n;
		occlusion = 1.0;
	}

	// The stripe a wet ball leaves, and on dry concrete nothing.
	vec3 unused = vec3(0.0);
	trail_mark(albedo, unused, roughness, world.xz, n.y, pixel);

	ALBEDO = albedo;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(normal), 0.0)).xyz);
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
	AO = occlusion;
	AO_LIGHT_AFFECT = 0.3;
}
