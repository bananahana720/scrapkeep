#ifndef SCRAPKEEP_WORLD_CONCRETE
#define SCRAPKEEP_WORLD_CONCRETE

// The poured concrete of World 1, the built companion of world_rock: the works scans in world metres,
// with what a tile cannot know taken from where a point stands. Every pour is its own tone, lift lines
// lie every LIFT_M of height and contraction joints every BLOCK_M along a wall, water runs down from
// ledges, lime weeps out of the lift lines and iron bleeds rust below itself.

#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/surface_wear.gdshaderinc"

uniform sampler2DArray works_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray works_nr : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 concrete_cream : source_color = vec3(0.72, 0.70, 0.65);

const float LIFT_M = 1.5;
const float BLOCK_M = 15.0;
// surfaces.json, stack "works": layer and its mean linear luminance.
const float STAINED = 0.0;
const float BOARDS = 2.0;
const float STAINED_LUM = 0.206;
const float BOARDS_LUM = 0.365;
const float BOARD_SEAM_V = 0.445;
// Metres to one tile of the stained scan, and between two holes of the form ties.
const float STAINED_M = 4.7;
const float TIE_M = 1.9;

struct Pour {
	vec3 albedo;
	vec3 normal;
	float roughness;
	float occlusion;
	// Of its own relief (surface_depth.gdshaderinc): 1 in the sun, and 1 on the face.
	float sunlit;
	float open;
	// The plane the scan was laid on, for what a caller draws on top.
	float along;
	float up;
	float pixel;
};

// The deepest the wall is broken, in metres.
const float CONCRETE_DEEP = 0.07;
const float SPALL_M = 7.3;

// What breaks the face of a wall near one spot, in metres along and up the wall.
struct DepthSite {
	// Where this pour lies on the stained scan.
	vec2 scan_from;
	float lift_y;
	float lift_open;
	float joint_at;
	vec2 tie_at;
	float tie_wide;
	// A point of the crack, how it leans there, and its half width: zero for no crack.
	vec4 crack;
	float crumbles;
	vec2 dx;
	vec2 dy;
};

// Where a wall has spalled: the face has burst off in plates a hand or two wide and the stones in it lie bare.
// 0 on the face, 1 from a few fingers inside the break on.
vec2 concrete_spall(vec2 at, vec2 dx, vec2 dy, float crumbles) {
	vec4 field = textureGrad(wear_fields, at / SPALL_M, dx / SPALL_M, dy / SPALL_M);
	float gone = 0.72 * field.r + 0.28 * field.a - crumbles;
	return smoothstep(vec2(0.0), vec2(0.02, 0.1), vec2(gone));
}

// Metres below the face of a wall.
float depth_below(vec2 at, DepthSite site) {
	vec2 turn = vec2(1.0, -1.0) / STAINED_M;
	float scan = textureGrad(works_ah, vec3(at * turn + site.scan_from, STAINED), site.dx * turn, site.dy * turn).a;
	float below = 0.014 * (1.0 - scan);
	vec2 spall = concrete_spall(at, site.dx, site.dy, site.crumbles);
	if (spall.x > 0.0) {
		float gravel = textureGrad(wear_fields, at / 0.83, site.dx / 0.83, site.dy / 0.83).g;
		below += spall.x * (0.035 * spall.y + 0.025 * (1.0 - gravel) + 0.01);
	}
	below = max(below, 0.03 * site.lift_open * (1.0 - smoothstep(0.003, 0.012 + 0.03 * scan, abs(at.y - site.lift_y))));
	below = max(below, 0.07 * (1.0 - smoothstep(0.022, 0.036, abs(at.x - site.joint_at))));
	below = max(below, 0.05 * step(0.001, site.tie_wide) * (1.0 - smoothstep(0.7, 1.0, length(at - site.tie_at) / max(site.tie_wide, 0.001))));
	below = max(below, 0.05 * step(0.0001, site.crack.w) * (1.0 - smoothstep(0.5, 1.5, abs(at.x - site.crack.x - site.crack.z * (at.y - site.crack.y)) / max(site.crack.w, 0.0001))));
	return min(below, CONCRETE_DEEP);
}

#include "res://assets/shaders/surface_depth.gdshaderinc"

// How much of a pixel a line `width` wide covers when its centre is `away` metres off.
float concrete_line(float away, float width, float pixel) {
	float hit = clamp((0.5 * (width + pixel) - away) / pixel, 0.0, 1.0);
	return hit * min(1.0, width / pixel);
}

// Water that left a ledge at height `from` and ran down: narrow runnels inside broad stains.
float concrete_run(float along, float y, float from, float reach) {
	float down = from - y;
	if (down < 0.0 || down > reach * 3.0) {
		return 0.0;
	}
	float wander = 0.35 * (world_patch(vec2(along * 0.35, y * 0.07)) - 0.5);
	float fine = world_patch(vec2((along + wander) * 1.9, y * 0.045 + from));
	float broad = world_patch(vec2((along + wander) * 0.27, y * 0.018 + from * 1.7));
	float long_fall = reach * (0.25 + 1.6 * world_patch(vec2(along * 0.55, from * 3.1)));
	float fade = exp(-down / long_fall) * smoothstep(0.0, 0.4, down);
	return smoothstep(0.5, 0.88, fine * 0.62 + broad * 0.55) * fade;
}

// Where the crack of a column runs at the height `y`, and how wide it gapes there.
vec2 concrete_crack(float column, float y) {
	float tall = floor(y / 6.0);
	if (world_grain(vec2(column + 57.0, tall)) <= 0.82) {
		return vec2(0.0);
	}
	float at = BLOCK_M * (column + (world_grain(vec2(column, tall)) - 0.5) * 0.7);
	float wander = 0.6 * (world_patch(vec2(y * 0.9, column)) - 0.5) + 0.14 * (world_patch(vec2(y * 6.0, column)) - 0.5);
	return vec2(at + wander, smoothstep(0.0, 0.2, fract(y / 6.0)) * smoothstep(0.0, 0.2, 1.0 - fract(y / 6.0)));
}

// How high a part of this wall has to lie in the order of its flakes to have burst off. The weather picks the places.
float concrete_crumbles(vec2 at) {
	return 0.96 - 0.15 * smoothstep(0.45, 0.8, world_patch(at / vec2(7.0, 4.0) + 21.0));
}

// A lift line is never quite level. It is one line for the pour below it and the pour above.
float concrete_wander(vec2 at) {
	return 0.07 * (world_patch(vec2(at.x * 1.7, floor(at.y / LIFT_M + 0.5))) - 0.5);
}

DepthSite concrete_site(vec2 at, vec2 dx, vec2 dy) {
	float lift = floor(at.y / LIFT_M);
	float column = floor(at.x / BLOCK_M + 0.5);
	float wavy = at.y + concrete_wander(at);
	float line = floor(wavy / LIFT_M + 0.5);
	vec2 tie = vec2(floor(at.x / TIE_M + 0.5), lift);
	float plug = world_grain(tie + 4.0);
	vec2 crack = concrete_crack(column, at.y);
	float lean = crack.y > 0.0 ? (concrete_crack(column, at.y + 0.05).x - crack.x) / 0.05 : 0.0;
	return DepthSite(vec2(world_grain(vec2(column, lift) + 17.0) * 3.0, world_grain(vec2(lift, column))),
			line * LIFT_M - wavy + at.y, smoothstep(0.3, 0.8, world_patch(vec2(at.x * 0.31, line * 3.7))),
			BLOCK_M * (floor(at.x / BLOCK_M) + 0.5),
			vec2(tie.x * TIE_M, (lift + 0.72) * LIFT_M), step(0.3, plug) * (0.0275 + 0.01 * plug),
			vec4(crack.x, at.y, lean, 0.011 * crack.y), concrete_crumbles(at), dx, dy);
}

// Shared poured-concrete evaluator: uses trunk `surface_sink` on close upright walls (when `eye` is active)
// and falls back to POM board micro-relief (`pom_march_array`) on midrange walls, slabs, and explicit frame callers.
Pour world_concrete_core(
		vec3 p,
		vec3 n,
		vec3 eye,
		vec3 pom_v_ts,
		vec3 pom_l_ts,
		float pom_cam_dist,
		bool pom_has_cam) {
	vec3 facet = world_facet(p, n);
	bool flat_top = abs(facet.y) > 0.72;
	vec2 face = flat_top ? p.xz : vec2(abs(facet.x) > abs(facet.z) ? p.z : p.x, p.y);
	vec3 u = flat_top ? vec3(1.0, 0.0, 0.0) : (abs(facet.x) > abs(facet.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
	vec3 v = flat_top ? vec3(0.0, 0.0, 1.0) : vec3(0.0, -1.0, 0.0);
	vec2 dx = dFdx(face);
	vec2 dy = dFdy(face);
	float pixel = max(max(length(dFdx(p)), length(dFdy(p))), 0.002);
	float share = depth_share(eye) * depth_upright(facet.y);
	Sunk sunk = Sunk(vec2(0.0), 0.0, vec2(0.0), 1.0, 1.0);
	if (share > 0.0) {
		sunk = surface_sink(face, eye, facet, u, -v, CONCRETE_DEEP, share, concrete_site(face, dx, dy));
		face += sunk.shift;
		p += u * sunk.shift.x - v * sunk.shift.y;
	}
	float along = face.x;
	float lift = flat_top ? floor(face.y / 4.0) : floor(p.y / LIFT_M);
	float column = floor(along / BLOCK_M + (flat_top ? 0.0 : 0.5));
	float block = world_grain(vec2(column, lift) + 17.0);
	// Board-marked pours carry their seams on the lift lines; the stained scan breaks them up.
	vec2 turned = vec2(along, flat_top ? face.y : -face.y);
	vec2 grad_x = vec2(dx.x, -dx.y);
	vec2 grad_y = vec2(dy.x, -dy.y);
	float boards_m = 2.0 * LIFT_M;
	vec2 board_uv = turned / boards_m + vec2(block * 7.0, BOARD_SEAM_V);

	vec2 pom_board_uv = board_uv;
	float pom_shadow = 1.0;
	float pom_fade = 0.0;
	float pom_px_min = min(length(dx), length(dy));
	float pom_fp_w = pom_footprint_fade(pom_px_min, 0.025, 0.085);
	if (share <= 0.01 && pom_quality > 0 && pom_has_cam && pom_cam_dist < 62.0 && pom_fp_w > 0.01) {
		float pom_w = pom_distance_fade(pom_cam_dist, 24.0, 60.0) * pom_fp_w;
		if (pom_w > 0.01) {
			PomHit pom_hit = pom_march_array(
					works_ah,
					BOARDS,
					board_uv,
					grad_x / boards_m,
					grad_y / boards_m,
					pom_v_ts,
					pom_l_ts,
					0.042,
					pom_w,
					6,
					16,
					4,
					0.74);
			pom_board_uv = pom_hit.uv;
			pom_shadow = pom_hit.shadow;
			pom_fade = pom_hit.fade;
		}
	}
	vec2 pom_delta_m = (pom_board_uv - board_uv) * boards_m;

	WorldScan boards;
	{
		vec4 ah = textureGrad(works_ah, vec3(pom_board_uv, BOARDS), grad_x / boards_m, grad_y / boards_m);
		vec4 nr = textureGrad(works_nr, vec3(pom_board_uv, BOARDS), grad_x / boards_m, grad_y / boards_m);
		vec2 tilt = nr.rg * 2.0 - 1.0;
		boards = WorldScan(ah, (u * tilt.x - v * tilt.y) / max(0.5, nr.b * 2.0 - 1.0), nr.a);
	}
	vec2 stain_uv = turned / STAINED_M + pom_delta_m / STAINED_M + vec2(block * 3.0, world_grain(vec2(lift, column)));
	vec4 stain_ah = textureGrad(works_ah, vec3(stain_uv, STAINED), grad_x / STAINED_M, grad_y / STAINED_M);
	vec4 stain_nr = textureGrad(works_nr, vec3(stain_uv, STAINED), grad_x / STAINED_M, grad_y / STAINED_M);
	float boards_tone = dot(boards.ah.rgb, vec3(0.2126, 0.7152, 0.0722)) / BOARDS_LUM;
	float stain_tone = dot(stain_ah.rgb, vec3(0.2126, 0.7152, 0.0722)) / STAINED_LUM;
	float worn = smoothstep(0.35, 0.75, world_patch(face / 11.0 + 3.7));
	float tone = mix(boards_tone, stain_tone, 0.62 + 0.3 * worn);
	float fine = 1.0 - smoothstep(0.03, 0.2, pixel);
	// Mottling a few metres and a few hands across, as a pour cures.
	tone += 0.17 * (world_patch(face / 2.3 + 8.0) - 0.5) + 0.12 * (world_patch(face / 0.55) - 0.5) * fine;
	// Grain the eye finds from a ball's distance.
	float grit = world_patch(face * 9.0) - 0.5;
	tone += 0.10 * grit * (1.0 - smoothstep(0.03, 0.12, pixel));
	vec3 cream = concrete_cream * mix(vec3(0.98, 0.99, 1.0), vec3(1.04, 1.0, 0.93), world_patch(face / 37.0));
	vec3 albedo = cream * max(0.45, 1.0 + 0.62 * (tone - 1.0));
	// Each pour, each column and each repair keeps its own shade.
	float shade = 1.0 + 0.13 * (block - 0.5) + 0.09 * (world_grain(vec2(column, 5.0)) - 0.5);
	shade *= 1.0 + 0.10 * (world_patch(face / vec2(52.0, 19.0)) - 0.5);
	if (world_grain(vec2(column + 31.0, lift * 3.0)) > 0.93) {
		albedo = mix(albedo, albedo * vec3(0.80, 0.82, 0.86), 0.85);
	}
	albedo *= shade;
	vec3 normal = n;
	vec3 slope = mix(boards.slope * mix(0.45, 0.52, pom_fade), (stain_nr.r - 0.5) * u - (stain_nr.g - 0.5) * v, 0.5 + 0.5 * worn) * mix(1.5, 1.95, pom_fade);
	normal += (slope - n * dot(n, slope)) * mix(0.15, mix(0.75, 0.88, pom_fade), fine);
	float occlusion = mix(1.0, pom_shadow, 0.68);
	albedo *= mix(1.0, pom_shadow, 0.48);
	float roughness = mix(0.86, mix(boards.roughness, stain_nr.a, 0.4), fine);
	if (!flat_top) {
		// Architectural parallax offset for recessed lift lines, joints and form-tie bores when POM drives depth.
		vec2 pom_arch_off = -(pom_v_ts.xy / max(pom_v_ts.z, 0.28)) * (0.045 * pom_fade);
		vec2 pom_sun_2d = normalize(pom_l_ts.xy + vec2(0.0001));
		float pom_arch_lit = smoothstep(0.05, 0.25, pom_l_ts.z) * pom_fade;
		// Lift lines: a ragged cold joint, stronger in some places than others, with the pale lip of the pour above.
		float wavy = p.y - pom_arch_off.y * 0.55 + concrete_wander(vec2(along, p.y));
		float to_lift = wavy - LIFT_M * floor(wavy / LIFT_M + 0.5);
		float open = 0.35 + 0.65 * world_patch(vec2(along * 0.31, floor(wavy / LIFT_M + 0.5) * 3.7));
		float seam = concrete_line(abs(to_lift), 0.04, pixel) * open;
		float lip = concrete_line(abs(to_lift - 0.07), 0.07, pixel) * open;
		albedo *= 1.0 - (0.28 + 0.16 * pom_arch_lit) * seam;
		albedo *= 1.0 + (0.07 + 0.10 * pom_arch_lit) * lip;
		float held = fract(p.y / LIFT_M);
		albedo *= 1.0 - 0.04 * (1.0 - smoothstep(0.0, 0.55, held));
		normal.y += (0.45 + 0.25 * pom_fade) * seam * sign(to_lift) * (1.0 - share);
		occlusion *= 1.0 - 0.25 * seam * pom_fade;
		// Contraction joints between the columns.
		float pom_along_j = along + pom_arch_off.x * 0.8;
		float to_joint = abs(pom_along_j - BLOCK_M * (floor(pom_along_j / BLOCK_M) + 0.5));
		float joint = concrete_line(to_joint, 0.09, pixel);
		albedo *= 1.0 - (0.45 + 0.15 * pom_arch_lit) * joint;
		albedo *= 1.0 + (0.07 + 0.09 * pom_arch_lit) * concrete_line(abs(to_joint - 0.12), 0.09, pixel);
		occlusion *= 1.0 - (0.3 + 0.22 * pom_fade) * joint;
		// Holes the form ties left, a row under each pour's top, some weeping rust.
		vec2 tie = vec2((fract(along / TIE_M + 0.5) - 0.5) * TIE_M, (fract(p.y / LIFT_M) - 0.72) * LIFT_M);
		vec2 pom_tie_in = tie + vec2(pom_arch_off.x, -pom_arch_off.y) * 0.9;
		float plug = world_grain(vec2(floor(along / TIE_M + 0.5), floor(p.y / LIFT_M)) + 4.0);
		float pom_tie_r = 0.055 + 0.02 * plug;
		float hole = concrete_line(length(tie), pom_tie_r, pixel) * (0.35 + 0.65 * step(0.3, plug));
		float pom_bore = concrete_line(length(pom_tie_in), pom_tie_r * 0.85, pixel) * (0.35 + 0.65 * step(0.3, plug));
		float pom_tie_sun = dot(normalize(tie + vec2(0.0001)), vec2(pom_sun_2d.x, -pom_sun_2d.y));
		albedo *= 1.0 + (0.10 + 0.16 * pom_arch_lit * max(-pom_tie_sun, 0.0)) * concrete_line(abs(length(tie) - pom_tie_r), 0.032, pixel);
		albedo *= 1.0 - mix(0.50, 0.42, pom_fade) * hole - 0.34 * pom_bore * pom_fade;
		occlusion *= 1.0 - 0.38 * max(hole, pom_bore) * pom_fade;
		normal.y -= (0.35 + 0.28 * pom_fade) * hole * sign(tie.y) * (1.0 - share);
		float weeps = step(0.86, world_grain(vec2(floor(along / TIE_M + 0.5), floor(p.y / LIFT_M))));
		float below_tie = clamp(-tie.y / 0.6, 0.0, 1.0);
		float tail = weeps * step(tie.y, 0.0) * concrete_line(abs(tie.x), 0.05 + 0.04 * below_tie, pixel) * (1.0 - below_tie);
		albedo = mix(albedo, vec3(0.20, 0.10, 0.05), tail * 0.7);
		// A few pours have cracked from top to bottom.
		vec2 cracked = concrete_crack(column, p.y);
		albedo *= 1.0 - 0.55 * cracked.y * concrete_line(abs(along - cracked.x), 0.018, pixel);
		// Lime weeping out of some lift lines and the joints: a soft bloom, never a fringe of icicles.
		float below = LIFT_M * (1.0 - held);
		float leak = smoothstep(0.72, 0.9, world_patch(vec2(along * 0.23, floor(p.y / LIFT_M) * 7.3)));
		float drip = world_patch(vec2(along * 1.7, floor(p.y / LIFT_M) * 1.9));
		float crust = leak * (1.0 - smoothstep(0.0, 0.15 + 1.1 * drip * drip, below));
		crust = max(crust, (1.0 - smoothstep(0.0, 0.2 + 0.5 * world_patch(vec2(p.y * 0.8, column)), to_joint))
				* smoothstep(0.62, 0.85, world_patch(vec2(column * 3.3, p.y * 0.11))));
		crust *= 0.3 + 0.7 * world_patch(face * vec2(5.0, 2.5));
		albedo = mix(albedo, vec3(0.70, 0.68, 0.61), crust * 0.6);
		roughness = mix(roughness, 0.95, crust);
		// Where the face has burst off: fresh, paler grey, the gravel of the mix in it, and damp dirt in the deepest of it.
		float spall = concrete_spall(face, dx, dy, concrete_crumbles(face)).x;
		if (spall > 0.0) {
			float gravel = textureGrad(wear_fields, face / 0.83, dx / 0.83, dy / 0.83).g;
			vec3 stones = mix(vec3(0.235, 0.205, 0.175), vec3(0.50, 0.465, 0.41), gravel);
			albedo = mix(albedo, stones * (0.85 + 0.3 * world_patch(face * 23.0)), spall * 0.9);
			roughness = mix(roughness, 0.96, spall);
		}
	}
	vec3 relief = u * sunk.slope.x - v * sunk.slope.y;
	normal += relief - n * dot(n, relief);
	// Air holes and bare aggregate, seen only from close.
	float close = 1.0 - smoothstep(0.008, 0.03, pixel);
	if (close > 0.0) {
		vec2 grid = face * 11.0;
		float pick = world_grain(floor(grid));
		// Each hole sits its own way in its cell and keeps its own size, so no lattice shows.
		vec2 away = fract(grid) - 0.5 - 0.5 * (vec2(fract(pick * 17.0), fract(pick * 53.0)) - 0.5);
		float size = 0.05 + 0.2 * fract(pick * 29.0) * fract(pick * 29.0);
		float speck = 1.0 - smoothstep(size * 0.5, size, length(away * vec2(1.0, 1.3)));
		float crowd = smoothstep(0.45, 0.75, world_patch(face * 1.3 + 2.0));
		albedo *= 1.0 - 0.45 * speck * step(1.0 - 0.14 * crowd, fract(pick * 7.0)) * close;
		albedo *= 1.0 + 0.2 * speck * step(pick, 0.07) * close;
	}
	return Pour(albedo, normalize(normal), roughness, occlusion, min(sunk.sunlit, pom_shadow), sunk.open, along, p.y, pixel);
}

Pour world_concrete_frame(vec3 p, vec3 n, vec3 pom_v_ts, vec3 pom_l_ts, float pom_cam_dist, bool pom_has_cam) {
	return world_concrete_core(p, n, vec3(0.0), pom_v_ts, pom_l_ts, pom_cam_dist, pom_has_cam);
}

// `eye` runs from the camera to p. Zero where no depth is wanted: in a shadow pass, and wherever balls roll.
Pour world_concrete(vec3 p, vec3 n, vec3 eye) {
	bool has_eye = dot(eye, eye) > 0.001;
	vec3 pom_v_ts = vec3(0.0, 0.0, 1.0);
	vec3 pom_l_ts = vec3(0.0, 0.0, 1.0);
	float pom_dist = 0.0;
	if (has_eye && pom_quality > 0) {
		vec3 pom_facet = world_facet(p, n);
		bool pom_flat = abs(pom_facet.y) > 0.72;
		vec3 pom_u = pom_flat ? vec3(1.0, 0.0, 0.0) : (abs(pom_facet.x) > abs(pom_facet.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
		vec3 pom_v = pom_flat ? vec3(0.0, 0.0, 1.0) : vec3(0.0, -1.0, 0.0);
		pom_l_ts = pom_project_dir(normalize(pom_sun_dir), pom_u, pom_v, pom_facet);
		vec3 pom_to_eye = -eye;
		pom_dist = length(pom_to_eye);
		pom_v_ts = pom_project_dir(pom_to_eye / max(pom_dist, 0.001), pom_u, pom_v, pom_facet);
		if (pom_v_ts.z < 0.0) {
			pom_v_ts = -pom_v_ts;
		}
	}
	return world_concrete_core(p, n, eye, pom_v_ts, pom_l_ts, pom_dist, has_eye);
}

Pour world_concrete(vec3 p, vec3 n) {
	return world_concrete(p, n, vec3(0.0));
}

// Dark, slightly glossy runs of water and algae below a ledge.
void concrete_streak(inout Pour s, float from, float reach, float strength) {
	float run = concrete_run(s.along, s.up, from, reach) * strength;
	s.albedo = mix(s.albedo, s.albedo * vec3(0.34, 0.32, 0.29), run);
	s.roughness = mix(s.roughness, 0.6, run * 0.6);
}

// Rust bleeding down from iron at (at, from), `half_wide` metres to each side.
void concrete_rust(inout Pour s, float at, float from, float half_wide, float reach) {
	float off = abs(s.along - at);
	float down = from - s.up;
	if (down < 0.0 || down > reach * 2.5 || off > half_wide * 1.8) {
		return;
	}
	float streak = world_patch(vec2(s.along * 4.0, s.up * 0.12 + at));
	float spread = half_wide * (0.55 + 0.45 * smoothstep(0.0, reach, down));
	float body = (1.0 - smoothstep(spread * 0.55, spread * (0.9 + 0.7 * streak), off))
			* exp(-down / (reach * (0.45 + streak))) * smoothstep(0.0, 0.25, down);
	body *= 0.45 + 0.75 * streak;
	s.albedo = mix(s.albedo, vec3(0.23, 0.092, 0.032) * (0.8 + 0.5 * streak), clamp(body, 0.0, 0.85));
}

#endif
