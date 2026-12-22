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
// The painted depth gauges: which side, where along the canal, and the floor's height there (the park_dam bake).
const vec3 GAUGES[5] = { vec3(1.0, -420.0, 151.6), vec3(-1.0, -300.0, 133.8), vec3(1.0, -180.0, 120.0), vec3(-1.0, -30.0, 107.1), vec3(1.0, 110.0, 95.2) };
// Across the canal, along it.
const vec2 SLAB = vec2(4.0, 5.0);

varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

// Stones bedded in soil, one to a cell of `bed` in the share of cells above `bare`: how much of the point a
// stone covers, and its shade, lit from above.
vec2 canal_stone(vec2 bed, bool steep, float bare) {
	bed += 0.9 * (vec2(world_patch(bed * 1.7), world_patch(bed * 1.7 + 7.0)) - 0.5);
	vec2 nest = floor(bed);
	vec2 off = fract(bed) - 0.5 - 0.3 * (vec2(world_grain(nest + 3.0), world_grain(nest + 8.0)) - 0.5);
	float radius = step(bare, world_grain(nest + 13.0)) * (0.2 + 0.3 * world_grain(nest + 5.0));
	float cover = 1.0 - smoothstep(radius - 0.1, radius, length(off) + 0.25 * (world_patch(bed * 4.0) - 0.5));
	float lit = clamp(0.5 + 1.4 * (steep ? off.x : -off.y), 0.0, 1.0);
	return vec2(cover * step(0.01, radius), (0.55 + 0.8 * lit) * (0.75 + 0.5 * world_grain(nest + 1.0)));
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
	// The pale paint above the flood line belongs to the sides: a drop's floor that rises into it stays floor.
	float pale_floor = smoothstep(0.75, 0.9, n.y) * plain * smoothstep(0.31, 0.4, lum);
	vec3 paint = COLOR.rgb * mix(1.0, 0.2 / max(lum, 0.2), pale_floor);
	vec3 cream = concrete_cream * dot(paint, vec3(0.2126, 0.7152, 0.0722)) / 0.30;
	vec3 albedo = mix(paint, cream, plain * 0.75) * mix(1.0, grain, 0.9);
	float roughness = s.roughness;
	vec3 normal = n + relief;
	float occlusion = 1.0;

	// The dressing's rust flood line, frayed as old water leaves it. A tide marks the sides: where the floor of a
	// drop crosses that height it stays concrete.
	if (sat > 0.55 && COLOR.r < 0.35 && COLOR.b > 0.12 * COLOR.r) {
		float held = smoothstep(0.3, 0.7, world_patch(face * vec2(1.7, 0.5)) * 0.7 + world_patch(face * 5.0) * 0.4);
		float on_side = 1.0 - smoothstep(0.86, 0.96, n.y);
		albedo = mix(concrete_cream * 0.55, COLOR.rgb, (0.3 + 0.6 * held) * on_side) * grain;
	}
	// Its dark bars and runs are stains in the concrete, not tape on it.
	if (sat < 0.5 && lum < 0.12 && abs(world.x - canal_x) > 0.8) {
		float held = smoothstep(0.35, 0.75, world_patch(face * vec2(0.8, 1.6) + 9.0) * 0.6 + world_patch(face * 4.0) * 0.45);
		albedo = mix(concrete_cream * 0.62 * grain, COLOR.rgb, 0.1 + 0.45 * held);
	}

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
	bool lost = plain > 0.5 && lum > 0.12 && other > 0.95 && abs(world.x - canal_x) > floor_half;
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

	// Stains a puddle leaves: a tide ring around a paler middle.
	float pool = world_patch(face / 6.5 + 11.0) + 0.18 * (world_patch(face * 0.8) - 0.5);
	float ring = 1.0 - smoothstep(0.0, 0.03, abs(pool - 0.68));
	float flat_ground = smoothstep(0.93, 0.99, n.y);
	albedo *= 1.0 - flat_ground * plain * (0.20 * ring + 0.08 * step(0.68, pool));
	// Dry silt, pale and dead matte, drifted in patches and packed against the joints.
	float drift = smoothstep(0.55, 0.78, world_patch(face / vec2(9.0, 17.0)) + 0.25 * (world_patch(face * 1.3) - 0.5));
	drift = max(drift, (1.0 - smoothstep(0.05, 0.5, min(from_joint.x, from_joint.y))) * smoothstep(0.5, 0.75, world_patch(face / 4.0)));
	// It packs deepest where the floor starts to curve up into a side.
	float corner = smoothstep(0.88, 0.95, n.y) * (1.0 - smoothstep(0.975, 0.996, n.y));
	drift = max(drift, corner * smoothstep(0.3, 0.6, world_patch(face / vec2(3.0, 11.0) + 5.0)));
	drift *= max(flat_ground, corner) * plain;
	albedo = mix(albedo, vec3(0.33, 0.25, 0.16) * (0.85 + 0.3 * world_patch(face * 7.0)), drift * 0.7);
	roughness = mix(roughness, 0.98, drift);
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
		for (int i = 0; i < 5; i++) {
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
			// Its shadow on the lining, downstream side.
			albedo *= 1.0 - 0.35 * step(0.45, aside) * (1.0 - smoothstep(0.45, 0.6, aside));
			roughness = mix(roughness, 0.55, on);
			normal = mix(normal, n, on);
			occlusion = mix(occlusion, 1.0, on);
		}
	}

	// The centre drain the dressing paints: an iron grating in a pale concrete frame, silted up in stretches.
	float across = abs(world.x - canal_x);
	if (lum < 0.05 && across < 0.8 && n.y > 0.75) {
		float frame = smoothstep(0.38, 0.38 + pixel, across);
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

	ALBEDO = albedo;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(normal), 0.0)).xyz);
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
	AO = occlusion;
	AO_LIGHT_AFFECT = 0.3;
}
