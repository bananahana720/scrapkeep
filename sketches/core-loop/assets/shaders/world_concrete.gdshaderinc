#ifndef SCRAPKEEP_WORLD_CONCRETE
#define SCRAPKEEP_WORLD_CONCRETE

// The poured concrete of World 1, the built companion of world_rock: the works scans in world metres,
// with what a tile cannot know taken from where a point stands. Every pour is its own tone, lift lines
// lie every LIFT_M of height and contraction joints every BLOCK_M along a wall, water runs down from
// ledges, lime weeps out of the lift lines and iron bleeds rust below itself.

#include "res://assets/shaders/world_surface.gdshaderinc"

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

struct Pour {
	vec3 albedo;
	vec3 normal;
	float roughness;
	float occlusion;
	// The plane the scan was laid on, for what a caller draws on top.
	float along;
	float up;
	float pixel;
};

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

Pour world_concrete(vec3 p, vec3 n) {
	vec3 facet = world_facet(p, n);
	bool flat_top = abs(facet.y) > 0.72;
	vec2 face = flat_top ? p.xz : vec2(abs(facet.x) > abs(facet.z) ? p.z : p.x, p.y);
	vec3 u = flat_top ? vec3(1.0, 0.0, 0.0) : (abs(facet.x) > abs(facet.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
	vec3 v = flat_top ? vec3(0.0, 0.0, 1.0) : vec3(0.0, -1.0, 0.0);
	vec2 dx = dFdx(face);
	vec2 dy = dFdy(face);
	float pixel = max(max(length(dFdx(p)), length(dFdy(p))), 0.002);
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
	WorldScan boards;
	{
		vec4 ah = textureGrad(works_ah, vec3(board_uv, BOARDS), grad_x / boards_m, grad_y / boards_m);
		vec4 nr = textureGrad(works_nr, vec3(board_uv, BOARDS), grad_x / boards_m, grad_y / boards_m);
		vec2 tilt = nr.rg * 2.0 - 1.0;
		boards = WorldScan(ah, (u * tilt.x - v * tilt.y) / max(0.5, nr.b * 2.0 - 1.0), nr.a);
	}
	vec2 stain_uv = turned / 4.7 + vec2(block * 3.0, world_grain(vec2(lift, column)));
	vec4 stain_ah = textureGrad(works_ah, vec3(stain_uv, STAINED), grad_x / 4.7, grad_y / 4.7);
	vec4 stain_nr = textureGrad(works_nr, vec3(stain_uv, STAINED), grad_x / 4.7, grad_y / 4.7);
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
	vec3 slope = mix(boards.slope * 0.45, (stain_nr.r - 0.5) * u - (stain_nr.g - 0.5) * v, 0.5 + 0.5 * worn) * 1.5;
	normal += (slope - n * dot(n, slope)) * mix(0.15, 0.75, fine);
	float occlusion = 1.0;
	float roughness = mix(0.86, mix(boards.roughness, stain_nr.a, 0.4), fine);
	if (!flat_top) {
		// Lift lines: a ragged cold joint, stronger in some places than others, with the pale lip of the pour above.
		float wavy = p.y + 0.07 * (world_patch(vec2(along * 1.7, lift)) - 0.5);
		float to_lift = wavy - LIFT_M * floor(wavy / LIFT_M + 0.5);
		float open = 0.35 + 0.65 * world_patch(vec2(along * 0.31, floor(wavy / LIFT_M + 0.5) * 3.7));
		float seam = concrete_line(abs(to_lift), 0.04, pixel) * open;
		float lip = concrete_line(abs(to_lift - 0.07), 0.07, pixel) * open;
		albedo *= 1.0 - 0.28 * seam;
		albedo *= 1.0 + 0.07 * lip;
		float held = fract(p.y / LIFT_M);
		albedo *= 1.0 - 0.04 * (1.0 - smoothstep(0.0, 0.55, held));
		normal.y += 0.45 * seam * sign(to_lift);
		// Contraction joints between the columns.
		float to_joint = abs(along - BLOCK_M * (floor(along / BLOCK_M) + 0.5));
		float joint = concrete_line(to_joint, 0.09, pixel);
		albedo *= 1.0 - 0.45 * joint;
		albedo *= 1.0 + 0.07 * concrete_line(abs(to_joint - 0.12), 0.09, pixel);
		occlusion *= 1.0 - 0.3 * joint;
		// Holes the form ties left, a row under each pour's top, some weeping rust.
		vec2 tie = vec2((fract(along / 1.9 + 0.5) - 0.5) * 1.9, (fract(p.y / LIFT_M) - 0.72) * LIFT_M);
		float plug = world_grain(vec2(floor(along / 1.9 + 0.5), floor(p.y / LIFT_M)) + 4.0);
		float hole = concrete_line(length(tie), 0.055 + 0.02 * plug, pixel) * (0.35 + 0.65 * step(0.3, plug));
		albedo *= 1.0 + 0.1 * concrete_line(abs(length(tie) - 0.055), 0.03, pixel);
		albedo *= 1.0 - 0.5 * hole;
		normal.y -= 0.35 * hole * sign(tie.y);
		float weeps = step(0.86, world_grain(vec2(floor(along / 1.9 + 0.5), floor(p.y / LIFT_M))));
		float below_tie = clamp(-tie.y / 0.6, 0.0, 1.0);
		float tail = weeps * step(tie.y, 0.0) * concrete_line(abs(tie.x), 0.05 + 0.04 * below_tie, pixel) * (1.0 - below_tie);
		albedo = mix(albedo, vec3(0.20, 0.10, 0.05), tail * 0.7);
		// A few pours have cracked from top to bottom.
		if (world_grain(vec2(column + 57.0, floor(p.y / 6.0))) > 0.82) {
			float at = BLOCK_M * (column + (world_grain(vec2(column, floor(p.y / 6.0))) - 0.5) * 0.7);
			float wander = 0.6 * (world_patch(vec2(p.y * 0.9, column)) - 0.5) + 0.14 * (world_patch(vec2(p.y * 6.0, column)) - 0.5);
			float crack = concrete_line(abs(along - at - wander), 0.018, pixel);
			crack *= smoothstep(0.0, 0.2, fract(p.y / 6.0)) * smoothstep(0.0, 0.2, 1.0 - fract(p.y / 6.0));
			albedo *= 1.0 - 0.55 * crack;
		}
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
	}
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
	return Pour(albedo, normalize(normal), roughness, occlusion, along, p.y, pixel);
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
