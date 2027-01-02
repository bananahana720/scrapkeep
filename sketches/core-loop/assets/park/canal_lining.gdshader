shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The dry canal's lining, on the paint the dam dressing lays over the ground: World 1's concrete
// (world_concrete.gdshaderinc), the floor cut into cast slabs and the walls poured in bays. Some panels are
// cracked, a few have spalled to their reinforcement, silt lies where water stood longest and runs stain the
// sides. All of it is in world metres and none of it is geometry, so the ball
// still rolls on the ground. The vertex colour is the dressing's: its tones, flood line and painted marks
// come through.

#include "res://assets/shaders/world_concrete.gdshaderinc"

// The centreline of the canal.
uniform float canal_x = 128.0;
// The lining's own pour: a grey cement, lighter and cooler than the cream of the walls built of it.
uniform vec3 lining_grey : source_color = vec3(0.75, 0.75, 0.73);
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

// Neighbouring slabs never match: a walk across the grid puts them well apart in its range.
float canal_kind(vec2 cell, float salt) {
	return fract(dot(cell, vec2(0.381966, 0.754878)) + 0.16 * world_grain(cell + salt));
}

// Whether a wall has a contraction joint at the lower end of panel `panel`: every third one does, and some
// between, so a bay is one, two or three panels long.
bool canal_joint(float panel) {
	float k = floor(panel + 0.5);
	return mod(k, 3.0) < 0.5 || world_grain(vec2(k, 91.0)) < 0.4;
}

// The bay that form panel `panel` belongs to, `along` metres into it: the bay's first panel, and how far
// its joints are below and above.
vec3 canal_bay(float panel, float along, float seed) {
	float k = panel + seed;
	float first = canal_joint(k) ? panel : (canal_joint(k - 1.0) ? panel - 1.0 : panel - 2.0);
	float above_m = SLAB.y - along + (canal_joint(k + 1.0) ? 0.0 : (canal_joint(k + 2.0) ? SLAB.y : 2.0 * SLAB.y));
	return vec3(first, along + (panel - first) * SLAB.y, above_m);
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
	// Each lane of the floor was cast on its own, so its cross joints do not meet its neighbour's.
	if (!steep) {
		face.y += floor(world_grain(vec2(floor(face.x / SLAB.x), 3.0)) * 4.0) * 0.25 * SLAB.y;
	}
	// Analytic world-space tangent basis matching `face` so board-marked concrete POM and architectural
	// seams/tie holes/spalled rebar cavities receive true camera parallax and sun self-shadowing.
	vec3 pom_u_raw = steep ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 pom_v_raw = steep ? (side_wall ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0)) : vec3(0.0, 0.0, 1.0);
	vec3 pom_uw = normalize(pom_u_raw - n * dot(n, pom_u_raw));
	vec3 pom_vw = normalize(pom_v_raw - n * dot(n, pom_v_raw));
	vec3 pom_to_eye = CAMERA_POSITION_WORLD - world;
	float pom_cam_dist = length(pom_to_eye);
	vec3 pom_view_w = pom_to_eye / max(pom_cam_dist, 0.001);
	vec3 pom_v_ts = pom_project_dir(pom_view_w, pom_uw, pom_vw, n);
	vec3 pom_l_ts = pom_project_dir(normalize(pom_sun_dir), pom_uw, pom_vw, n);
	// Scaled so the pour's own blocks (15 by 4) end on slab joints.
	Pour s = world_concrete_frame(vec3(face.x * 1.25, 0.0, face.y * 0.8), vec3(0.0, 1.0, 0.0), pom_v_ts, pom_l_ts, pom_cam_dist, !IN_SHADOW_PASS);
	vec3 pom_wx = dFdx(world);
	vec3 pom_wy = dFdy(world);
	float pixel = max(max(length(pom_wx), length(pom_wy)), 0.002);
	float pom_px_min = max(min(length(pom_wx), length(pom_wy)), 0.002);
	float pom_arch_w = (!IN_SHADOW_PASS && pom_quality > 0)
			? pom_distance_fade(pom_cam_dist, 24.0, 60.0) * pom_footprint_fade(pom_px_min, 0.025, 0.085) * pom_grazing_fade(pom_v_ts.z) * pom_depth_scale
			: 0.0;
	vec2 pom_arch_off = -(pom_v_ts.xy / max(pom_v_ts.z, 0.24)) * pom_arch_w;
	vec2 pom_sun2 = normalize(pom_l_ts.xy + vec2(0.0001));
	float pom_lit = smoothstep(0.05, 0.25, pom_l_ts.z) * pom_arch_w;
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
	vec3 albedo = mix(COLOR.rgb, lining_grey * tone, plain * 0.94) * mix(1.0, grain, 0.7);
	float roughness = s.roughness;
	vec3 normal = n + relief * mix(1.0, 1.35, pom_arch_w);
	float occlusion = s.occlusion;

	// The floor is pale grey-brown pour, a shade darker than the sides above the old water.
	float off_centre = abs(world.x - canal_x);
	float above = world.y - floor_height(world.z);
	float floor_face = smoothstep(0.86, 0.95, n.y) * plain;
	vec3 pale = lining_grey * vec3(0.88, 0.85, 0.79) * mix(1.0, grain, 0.8);
	albedo = mix(albedo, pale, floor_face * 0.88);

	vec2 at = face / SLAB;
	vec2 cell = floor(at);
	vec2 in_m = fract(at) * SLAB;
	vec2 from_joint = min(in_m, SLAB - in_m);
	// `cell` is one pour and `leaf` one form panel; on the floor a slab is both.
	vec2 leaf = cell;
	vec2 in_panel = from_joint;
	float panel = floor(at.y);
	float along = in_m.y;
	float side_m = from_joint.x;
	// Each wall bay was poured by itself, so its lift lines stand at their own height.
	vec3 bay = canal_bay(panel, along, steep ? 0.0 : cell.x * 37.0);
	if (steep) {
		float raised = face.x + floor(world_grain(vec2(bay.x, 57.0)) * 4.0) * 0.25 * SLAB.x;
		float lift = floor(raised / SLAB.x);
		in_m.x = raised - lift * SLAB.x;
		side_m = min(in_m.x, SLAB.x - in_m.x);
		cell.x = lift;
	}
	leaf = vec2(cell.x, panel);
	cell.y = bay.x;
	from_joint = vec2(side_m, min(bay.y, bay.z));
	in_panel = vec2(side_m, min(along, SLAB.y - along));
	float own = world_grain(cell + (steep ? 141.0 : 41.0));
	float other = world_grain(cell.yx + 7.0);
	// A floor's slabs differ less than a wall's bays: the ball has to stay the clearest thing on it.
	albedo *= mix(1.0, (steep ? 0.82 : 0.9) + (steep ? 0.32 : 0.18) * canal_kind(cell, 41.0), plain);
	albedo *= mix(vec3(1.0), mix(vec3(0.97, 0.99, 1.03), vec3(1.04, 1.0, 0.94), canal_kind(cell.yx, 17.0)), plain);
	// Slabs have settled: each catches the light a little differently.
	normal.x += 0.09 * (own - 0.5);
	normal.z += 0.09 * (other - 0.5);

	// The forms each wall slab was cast in left their own face on it: sawn boards, a smooth sheet, air
	// pockets where the pour was not worked, or lime washed down from the joint above.
	if (steep && plain > 0.5) {
		float formed = floor(canal_kind(cell.yx + 3.0, 77.0) * 4.0);
		float near = 1.0 - smoothstep(0.02, 0.1, pixel);
		if (formed < 1.0) {
			float board = in_m.y / 0.31;
			float tone_of = world_grain(vec2(floor(board), cell.x * 13.0 + cell.y * 7.0));
			albedo *= 1.0 + 0.09 * (tone_of - 0.5) * (1.0 - smoothstep(0.06, 0.2, pixel));
			albedo *= 1.0 - 0.08 * concrete_line(abs(fract(board + 0.5) - 0.5) * 0.31, 0.012, pixel);
		} else if (formed < 2.0) {
			float level = 0.9 + 0.8 * world_grain(cell + 33.0);
			albedo *= 1.07 - 0.12 * step(in_m.x, level);
			albedo *= 1.0 - 0.2 * concrete_line(abs(in_m.x - level), 0.015, pixel);
		} else if (formed < 3.0) {
			float patchy = smoothstep(0.52, 0.72, world_patch(face * 0.8 + cell * 3.1));
			patchy *= 1.0 - smoothstep(0.8, 2.6, in_m.x);
			float pock = smoothstep(0.55, 0.75, world_patch(face * 4.5 + 2.0 * world_patch(face * 1.7))) * near + 0.3 * (1.0 - near);
			albedo *= 1.0 - 0.28 * patchy * pock;
		} else {
			float top = SLAB.x - in_m.x;
			float drip = world_patch(vec2(face.y * 2.1, cell.x * 5.0 + cell.y));
			float bloom = 1.0 - smoothstep(0.0, 0.25 + 2.8 * drip * drip, top);
			bloom *= smoothstep(0.42, 0.72, world_patch(vec2(face.y * 0.8, cell.x * 9.0)));
			bloom *= 0.55 + 0.45 * world_patch(face * vec2(5.0, 9.0));
			albedo = mix(albedo, vec3(0.62, 0.62, 0.58), 0.7 * bloom);
		}
	}

	// Joints: a dark sealed gap between two worn arrises, finer on the floor than up the walls.
	float wide = steep ? 0.09 : 0.045;
	float arris_at = 0.5 * wide + 0.065;
	float to_joint = min(from_joint.x, from_joint.y);
	vec2 pom_j_in = abs(from_joint + abs(pom_arch_off) * 0.042);
	float gap = max(concrete_line(from_joint.x, wide, pixel), concrete_line(from_joint.y, wide, pixel));
	float pom_gap_deep = max(concrete_line(pom_j_in.x, wide * 0.85, pixel), concrete_line(pom_j_in.y, wide * 0.85, pixel));
	float arris = max(concrete_line(abs(from_joint.x - arris_at), wide, pixel), concrete_line(abs(from_joint.y - arris_at), wide, pixel));
	albedo *= 1.0 + (steep ? 0.12 : 0.07 + 0.10 * pom_lit) * arris * plain;
	// Noise is only worked out where its mark can show, here and below.
	float sanded = max(concrete_line(from_joint.x, 0.11, pixel), concrete_line(from_joint.y, 0.11, pixel));
	if (sanded > 0.0) {
		// Some joints have held their seal and some have opened; blown sand fills a floor joint for stretches.
		float opened = 0.55 + 0.45 * world_patch(face * 0.35 + 3.0);
		float filled = steep ? 0.0 : smoothstep(0.56, 0.7, world_patch(world.xz * 0.21 + 19.0));
		albedo *= 1.0 - mix(0.3, steep ? 0.38 : 0.4, plain) * max(gap, pom_gap_deep * 0.85 * pom_arch_w) * opened * (1.0 - filled);
		albedo = mix(albedo, vec3(0.36, 0.25, 0.165), 0.8 * filled * sanded * plain);
	}
	// Arrises broken off along a stretch of joint: on the floor a bite up to a hand deep.
	if (to_joint < 0.5) {
		float ragged = world_patch(face * 1.6) - 0.5 + 0.4 * (world_patch(face * 5.0) - 0.5);
		float spall = smoothstep(0.68, 0.76, world_patch(face * 0.9 + 3.0));
		float bite = steep ? 0.0 : 0.09;
		float broken = spall * (1.0 - smoothstep(0.06 + bite, 0.16 + bite, to_joint + (steep ? 0.12 : 0.24) * ragged)) * (1.0 - gap);
		if (broken > 0.0) {
			albedo = mix(albedo, albedo * vec3(0.76, 0.71, 0.64) * (0.8 + 0.4 * world_patch(face * 14.0)), broken * plain);
		}
	}
	// A few floor bays have settled a finger or two: a shaded step along two of their edges and a slight lean.
	if (!steep && world_grain(cell + 88.0) > 0.92) {
		float step_line = max(concrete_line(abs(in_m.x - 0.06), 0.07, pixel), concrete_line(abs(bay.y - 0.06), 0.07, pixel));
		albedo *= 1.0 - (0.3 * step_line + 0.04) * plain;
		normal.x += 0.07;
		normal.z += 0.05;
	}
	occlusion *= 1.0 - (0.32 + 0.25 * pom_arch_w) * max(gap, pom_gap_deep * 0.7 * pom_arch_w);
	if (gap > 0.01 && pom_arch_w > 0.01) {
		vec2 pom_j_sign = vec2(in_m.x < 0.5 * SLAB.x ? -1.0 : 1.0, bay.y < bay.z ? -1.0 : 1.0);
		vec2 pom_j_tilt = vec2(concrete_line(from_joint.x, wide * 1.4, pixel) * pom_j_sign.x, concrete_line(from_joint.y, wide * 1.4, pixel) * pom_j_sign.y);
		normal += (pom_uw * pom_j_tilt.x + pom_vw * pom_j_tilt.y) * (0.48 * pom_arch_w);
	}

	// Cracked slabs, each broken its own way: a corner knocked off, or a crack that runs in from one edge
	// and dies before it reaches the other.
	if (world_grain(leaf + 23.0) > 0.72) {
		float wander = 0.3 * (world_patch(face * 1.3 + leaf * 7.3) - 0.5) + 0.12 * (world_patch(face * 6.0) - 0.5);
		float shape = world_grain(leaf + 3.0);
		float away = 9.0;
		float width = 0.03;
		if (shape < 0.4) {
			vec2 corner = vec2(shape < 0.2 ? in_m.x : SLAB.x - in_m.x, world_grain(leaf + 9.0) < 0.5 ? in_m.y : SLAB.y - in_m.y);
			float cut = 0.9 + 1.5 * world_grain(leaf + 19.0);
			away = abs(corner.x * (0.7 + 0.8 * world_grain(leaf + 2.0)) + corner.y - cut + 2.0 * wander) * 0.65;
		} else {
			bool across = shape > 0.7;
			vec2 m = across ? in_m.yx : in_m;
			vec2 size = across ? SLAB.yx : SLAB;
			float from_edge = world_grain(leaf + 9.0) < 0.5 ? m.y : size.y - m.y;
			float reach = size.y * (0.3 + 0.55 * world_grain(leaf + 19.0));
			float line = size.x * (0.2 + 0.6 * world_grain(leaf + 2.0)) + (world_grain(leaf + 12.0) - 0.5) * 0.9 * from_edge + wander;
			width *= 1.0 - smoothstep(0.55 * reach, reach, from_edge);
			away = abs(m.x - line);
		}
		float crack = width > 0.002 ? concrete_line(away, width, pixel) : 0.0;
		albedo *= 1.0 - (steep ? 0.6 : 0.35) * crack;
		normal.x += 0.3 * crack;
	}

	// The forms were bolted on a grid, two rows up each slab and three along it. Half the holes were filled
	// with mortar of another batch, some weep rust, the rest stand open.
	if (steep && plain > 0.5) {
		vec2 pitch = SLAB / vec2(2.0, 3.0);
		vec2 nest = floor(in_m / pitch);
		// x is down the wall's height here, as face is: up, then along.
		vec2 from = in_m - (nest + 0.5) * pitch;
		vec2 id = leaf * vec2(2.0, 3.0) + nest;
		float pick = world_grain(id + 61.0);
		// A hole smaller than a pixel fades as its share of the pixel does, so it never crawls.
		float reach = max(0.07, 0.8 * pixel);
		float share = (0.07 * 0.07) / (reach * reach);
		float disc = (1.0 - smoothstep(reach - 0.5 * pixel, reach + 0.5 * pixel, length(from))) * share;
		vec2 pom_bore_from = from + pom_arch_off * 0.068;
		float pom_bore = (1.0 - smoothstep(reach * 0.85 - 0.5 * pixel, reach * 0.85 + 0.5 * pixel, length(pom_bore_from))) * share;
		float pom_rim_lit = dot(normalize(from + vec2(0.0001)), pom_sun2);
		if (pick < 0.5) {
			albedo *= 1.0 + disc * (mix(0.72, 1.2, step(0.5, fract(pick * 13.0))) - 1.0);
			albedo *= 1.0 - 0.18 * concrete_line(abs(length(from) - reach), 0.012, pixel);
		} else {
			albedo *= 1.0 - 0.52 * disc - 0.36 * pom_bore * pom_arch_w;
			occlusion *= 1.0 - (0.50 * disc + 0.32 * pom_bore * pom_arch_w);
			albedo *= 1.0 + (0.14 + 0.22 * pom_lit * max(-pom_rim_lit, 0.0)) * concrete_line(abs(length(from) - reach - 0.02), 0.025, pixel);
			normal -= (pom_uw * from.x + pom_vw * from.y) / max(length(from), 0.02) * (0.55 * disc * pom_arch_w);
		}
		if (pick > 0.86) {
			float below = -from.x;
			float fall = world_grain(id + 3.0);
			float weep = step(0.0, below) * (1.0 - smoothstep(0.05, 0.12 + 0.85 * fall * fall, below));
			weep *= concrete_line(abs(from.y + 0.09 * (world_patch(vec2(below * 3.0, id.y)) - 0.5)), 0.05 + 0.14 * world_grain(id + 8.0), pixel);
			albedo = mix(albedo, vec3(0.19, 0.09, 0.045), (0.35 + 0.4 * world_grain(id + 11.0)) * weep);
		}
	}

	// Stains a puddle leaves: a tide ring around a paler middle.
	float flat_ground = smoothstep(0.93, 0.99, n.y);
	if (flat_ground > 0.0) {
		float pool = world_patch(vec2(world.x / 3.4, world.z / 19.0) + 11.0) + 0.18 * (world_patch(vec2(world.x * 0.9, world.z * 0.2)) - 0.5);
		float ring = 1.0 - smoothstep(0.0, 0.03, abs(pool - 0.68));
		albedo *= 1.0 - flat_ground * plain * (0.09 * ring + 0.05 * smoothstep(0.66, 0.7, pool));
	}
	if (floor_face > 0.0) {
		float wet = smoothstep(0.64, 0.8, 0.75 * world_patch(vec2(world.x * 1.1, world.z * 0.045)) + 0.35 * world_patch(vec2(world.x * 3.0, world.z * 0.2)));
		albedo *= 1.0 - 0.12 * wet * floor_face;
	}
	// The track the ball and the pigs have polished either side of the drain, and the scuffs they leave.
	float wander = world_patch(vec2(world.z / 17.0, 3.0)) - 0.5;
	float track = smoothstep(1.0, 2.6, off_centre) * (1.0 - smoothstep(6.0, 9.0, off_centre + 3.0 * wander)) * floor_face;
	albedo = mix(albedo, albedo * vec3(1.17, 1.19, 1.22), track);
	roughness = mix(roughness, 0.45, track * 0.85);
	float scuff = 0.0;
	for (int i = 0; i < 4 && floor_face > 0.0; i++) {
		float side = i < 2 ? -1.0 : 1.0;
		float lane = side * (i % 2 == 0 ? 3.1 : 6.2);
		float off_lane = world.x - canal_x - lane;
		// A lane wanders 0.55 m at most; further off than that and its width, it is not here.
		if (abs(off_lane) > 0.65 + 0.5 * pixel) {
			continue;
		}
		off_lane -= 1.1 * (world_patch(vec2(world.z / 34.0, float(i) * 7.0)) - 0.5);
		float here = smoothstep(0.6, 0.78, world_patch(vec2(world.z / 5.0, float(i) * 13.0 + 1.0)));
		float tread = 0.55 + 0.45 * step(0.35, world_patch(vec2(world.z * 4.0, float(i))));
		scuff = max(scuff, concrete_line(abs(off_lane), 0.2, pixel) * here * tread);
	}
	albedo *= 1.0 - 0.24 * scuff * floor_face;
	// Red sand blown against the sides in fans, and caught in the joints. Close by, its edge breaks into grains.
	float sand = 0.0;
	if (n.y > 0.7 && plain > 0.0) {
		float fan = smoothstep(0.4, 0.8, world_patch(vec2(world.z / 8.0, sign(world.x - canal_x) * 5.0)));
		float ripple = world_patch(world.xz * 0.9) - 0.5;
		float edge = 13.4 - 3.4 * fan + 1.6 * ripple;
		sand = smoothstep(edge - 1.0, edge + 1.8, off_centre) * (1.0 - smoothstep(0.5 + fan, 1.1 + 1.4 * fan, above + 0.4 * ripple));
		float caught = (1.0 - smoothstep(0.06, 0.45, min(from_joint.x, from_joint.y))) * smoothstep(0.48, 0.7, world_patch(face / 4.0 + 8.0));
		sand = max(sand, 0.6 * caught * floor_face * (1.0 - 0.8 * track));
		float thin = smoothstep(0.62, 0.86, world_patch(world.xz / vec2(7.0, 13.0)) + 0.3 * ripple) * floor_face * (1.0 - track);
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
	}
	// The last water's mark, dry, a little way up the sides: the foot below it is a shade darker, and its edge
	// shows only in stretches. A hard unbroken line there reads as a pipe.
	float side_foot = smoothstep(10.0, 11.5, off_centre) * step(-0.3, above) * plain * (1.0 - sand);
	if (side_foot > 0.0) {
		float line_at = 0.42 + 0.09 * (world_patch(vec2(world.z * 0.7, 2.0)) - 0.5) + 0.05 * (world_patch(world.xz * 3.0) - 0.5);
		float held = smoothstep(0.35, 0.7, world_patch(vec2(world.z * 0.23, 9.0)));
		albedo *= 1.0 - side_foot * (0.12 * (1.0 - smoothstep(line_at - 0.14, line_at, above)) + 0.16 * held * concrete_line(abs(above - line_at), 0.08, pixel));
	}
	// The old flood's rust tide: a ragged top edge, fading downward, drawn out into drips.
	float wet_side = smoothstep(9.0, 11.0, off_centre) * (1.0 - smoothstep(0.86, 0.96, n.y));
	if (wet_side * plain > 0.0) {
		float drip = world_patch(vec2(world.z * 2.3, 17.0));
		float under = FLOOD_LINE_M + 0.22 * (world_patch(vec2(world.z * 0.6, 8.0)) - 0.5) + 0.09 * (world_patch(vec2(world.z * 4.0, above * 3.0)) - 0.5) - above;
		float reach = 0.35 + 1.9 * smoothstep(0.55, 0.85, drip);
		float tide = smoothstep(-0.04, 0.04, under) * (1.0 - smoothstep(0.1, reach, under));
		tide *= 0.55 + 0.45 * smoothstep(0.3, 0.7, world_patch(face * vec2(1.7, 0.5)) * 0.7 + world_patch(face * 5.0) * 0.4);
		albedo = mix(albedo, vec3(0.20, 0.095, 0.048) * grain, 0.6 * tide * wet_side * plain);
		albedo *= 1.0 - 0.16 * smoothstep(0.0, 0.5, under) * wet_side * plain;
	}

	// Runs down the side slopes.
	float side = 1.0 - smoothstep(0.88, 0.97, n.y);
	if (side > 0.0) {
		float run = smoothstep(0.58, 0.82, world_patch(vec2(world.z * 1.3, world.x * 0.06)) * 0.65 + world_patch(vec2(world.z * 0.21, 4.0)) * 0.5);
		albedo = mix(albedo, albedo * vec3(0.60, 0.57, 0.52), side * run * 0.75);
	}

	// Where rust swelled the bars the face has broken away in a shell: a ragged edge, a step a hand's finger
	// deep, the broken stone and the bars behind it, and their rust run down the wall below.
	if (steep && plain > 0.5 && world_grain(leaf.yx + 7.0) > 0.93) {
		float radius = 0.35 + 0.65 * world_grain(leaf + 71.0);
		float tall = 0.55 + 0.6 * world_grain(leaf + 72.0);
		// The panel's lower corner is at in_m's zero, so the whole shell lies inside the panel.
		vec2 middle = vec2(radius * tall + 0.25 + (SLAB.x - 2.0 * radius * tall - 0.5) * world_grain(leaf + 73.0),
				radius + 0.25 + (SLAB.y - 2.0 * radius - 0.5) * world_grain(leaf + 74.0));
		vec2 from = vec2(in_m.x, fract(at.y) * SLAB.y) - middle;
		float torn = 0.7 * (world_patch(face * 2.1 + leaf * 3.3) - 0.5) + 0.3 * (world_patch(face * 6.5) - 0.5);
		float out_by = length(from / vec2(tall, 1.0)) / radius;
		float inside = (1.0 - out_by + torn) * radius * min(tall, 1.0);
		float near = 1.0 - smoothstep(0.02, 0.1, pixel);
		// The bars' rust, down from the lower edge in a few narrow runs.
		float down = -from.x - 0.6 * radius * tall;
		float runs = smoothstep(0.45, 0.8, world_patch(vec2(from.y * 7.0, leaf.x * 11.0 + leaf.y)));
		float stain = step(0.0, down) * (1.0 - smoothstep(0.2, 0.6 + 1.6 * world_grain(leaf + 75.0), down));
		stain *= (1.0 - smoothstep(0.45 * radius, 0.85 * radius, abs(from.y))) * runs * clamp(-inside / 0.05, 0.0, 1.0);
		albedo = mix(albedo, vec3(0.21, 0.095, 0.04), 0.6 * stain);
		// The arris of the break is fresher than the weathered face round it.
		albedo *= 1.0 + 0.18 * clamp(1.0 - abs(inside + 0.04) / 0.04, 0.0, 1.0) * near;
		float hole = clamp(inside / pixel + 0.5, 0.0, 1.0);
		if (hole > 0.0) {
			vec2 pom_bed_face = face + pom_arch_off * 0.075;
			vec2 pom_bar_face = face + pom_arch_off * 0.042;
			vec2 stones = canal_stone(pom_bed_face * 11.0, true, 0.35);
			vec3 broken_face = lining_grey * vec3(0.60, 0.55, 0.48) * (0.8 + 0.4 * world_patch(pom_bed_face * 3.0));
			broken_face = mix(broken_face, lining_grey * vec3(0.5, 0.45, 0.4) * stones.y, stones.x * near);
			// Bars a hand apart, floating in front of the recessed broken rubble with cast shadow behind them.
			vec2 bar = abs(fract(pom_bar_face / vec2(0.34, 0.42) + 0.5) - 0.5) * vec2(0.34, 0.42);
			vec2 pom_bar_sh = abs(fract((pom_bed_face - pom_sun2 * 0.032) / vec2(0.34, 0.42) + 0.5) - 0.5) * vec2(0.34, 0.42);
			float bare = smoothstep(0.05, 0.12, inside);
			float across = concrete_line(bar.x, 0.035, pixel);
			float upright = concrete_line(bar.y, 0.03, pixel);
			float iron = max(across, upright) * bare;
			float pom_iron_sh = max(concrete_line(pom_bar_sh.x, 0.038, pixel), concrete_line(pom_bar_sh.y, 0.034, pixel)) * bare * (1.0 - iron);
			broken_face *= 1.0 - (0.35 + 0.32 * pom_lit) * pom_iron_sh;
			broken_face = mix(broken_face, vec3(0.17, 0.068, 0.028) * (0.7 + 0.6 * world_patch(pom_bar_face * 8.0)), iron);
			// The step: its sun-facing rim casts a deep shadow into the cavity and the opposite rim catches light.
			float rim = 1.0 - smoothstep(0.02, 0.14, inside);
			float upper = clamp(dot(normalize(from + vec2(0.0001)), pom_sun2) * 0.65 + 0.5, 0.0, 1.0);
			broken_face *= 1.0 - (0.62 + 0.16 * pom_lit) * rim * upper;
			broken_face *= 1.0 + (0.35 + 0.18 * pom_lit) * rim * (1.0 - upper) * near;
			albedo = mix(albedo, broken_face, hole);
			roughness = mix(roughness, mix(0.97, 0.52, iron), hole);
			vec2 away = from / max(length(from), 0.001) * rim * 0.78;
			vec2 lump = vec2(world_patch(pom_bed_face * 6.0 + 9.0), world_patch(pom_bed_face * 6.0 + 23.0)) - 0.5;
			vec2 tilt = -away + lump * 0.95 * near;
			vec3 leaned = n + (side_wall ? vec3(0.0, tilt.x, tilt.y) : vec3(tilt.y, tilt.x, 0.0));
			normal = mix(normal, leaned, hole);
			occlusion = mix(occlusion, 1.0 - (0.38 + 0.28 * pom_arch_w) * rim * upper, hole);
		}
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

	// The centre drain the dressing paints: single gratings in steel frames, set flush in the floor. Some are
	// bent, some silted up, some plated over, and the floor's cross joints break the line. Nothing is a hole.
	if (lum < 0.05 && off_centre < 0.8 && n.y > 0.75 && from_joint.y > 0.3) {
		float at_unit = world.z / 1.25;
		float unit = floor(at_unit);
		float into = fract(at_unit) * 1.25;
		float state = world_grain(vec2(unit, 5.0));
		float end = min(into, 1.25 - into);
		float within = clamp((0.34 - off_centre) / pixel + 0.5, 0.0, 1.0) * clamp((end - 0.03) / pixel + 0.5, 0.0, 1.0);
		bool bent = state > 0.72 && state <= 0.82;
		// A bent one has its bars knocked askew.
		float across = into + (bent ? (world.x - canal_x) * 0.3 + 0.03 * sin(world.x * 11.0 + unit) : 0.0);
		float bar = mix(0.55, step(fract(across / 0.11), 0.55), 1.0 - smoothstep(0.015, 0.045, pixel));
		vec3 iron = vec3(0.12, 0.088, 0.062) * (0.75 + 0.5 * world_patch(vec2(world.x * 6.0, world.z * 1.7)));
		vec3 grate = mix(vec3(0.05, 0.042, 0.035), iron, bar);
		float frame = max(clamp((off_centre - 0.27) / pixel + 0.5, 0.0, 1.0), clamp((0.1 - end) / pixel + 0.5, 0.0, 1.0));
		grate = mix(grate, iron * 1.25, frame);
		vec3 silt = vec3(0.26, 0.19, 0.12) * (0.85 + 0.3 * world_patch(world.xz * 7.0));
		float silted = smoothstep(0.5, 0.75, world_patch(vec2(world.z * 0.09, 2.0)) + 0.3 * (world_patch(world.xz * 2.5) - 0.5));
		if (state > 0.82 && state <= 0.93) {
			silted = max(silted, 0.9);
		}
		grate = mix(grate, silt, silted * 0.85);
		// A plate laid over a missing one.
		if (state > 0.93) {
			grate = mix(lining_grey * vec3(0.55, 0.52, 0.47) * (0.8 + 0.4 * world_patch(world.xz * 3.0)), iron, 0.5 * frame);
		}
		albedo = mix(albedo, grate, within);
		roughness = mix(roughness, mix(0.6, 0.95, silted), within);
		normal = mix(normal, n, within);
		occlusion = mix(occlusion, 1.0, within);
	}

	ALBEDO = albedo;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(normal), 0.0)).xyz);
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
	AO = occlusion;
	AO_LIGHT_AFFECT = 0.3;
}
