shader_type spatial;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/loose_fade.gdshaderinc"

// Rock of the basalt_cliff_* pieces. The columns, their joints and their breaks are in the mesh, so nothing here
// draws a pattern of its own: the shared scans give the grain, the mesh says where an edge or a joint runs.
//   COLOR  r dust and soil, g tone of the drum, b open sky, a 1 where the piece stands on the ground, 0 on parts that fly
//   UV     place on a column's side in metres, x from its middle, y from the joint below
//   UV2    that side's width and height, 0 on the far mesh

varying vec3 at;
varying vec3 side;
varying float foot;
varying flat float flies;

// The light of the cave is warm: under it this grey comes out as the dark grey-brown of the rock round it.
const vec3 FRESH = vec3(0.268, 0.258, 0.258);
// Dust off the ground, on the tops and round the foot.
const vec3 DUST = vec3(0.500, 0.385, 0.285);
const vec3 RUST = vec3(0.235, 0.128, 0.066);
// The cliff stands in even shade, where every side of a column would come out alike. The great room opens to this side,
// so the sides that look there are paler.
const vec3 OPEN = vec3(0.78, 0.36, 0.51);
const float FORM = 0.42;
// Means of the two scans. They are dark, so their grain only shows measured against these.
const vec3 SLAB = vec3(0.0420, 0.0331, 0.0245);
const vec3 CRUST = vec3(0.0957, 0.0682, 0.0431);
const float GAIN = 0.30;

// Rock that breaks is dried out and pale, so it stands out from the solid rock beside it.
uniform vec3 bleach = vec3(1.0);

void vertex() {
	flies = COLOR.a < 0.5 ? 1.0 : 0.0;
	if (flies > 0.5) {
		VERTEX *= chase_piece(NODE_POSITION_WORLD, inverse(MAIN_CAM_INV_VIEW_MATRIX));
	}
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	side = MODEL_NORMAL_MATRIX * NORMAL;
	foot = VERTEX.y * length(MODEL_MATRIX[1].xyz);
}

void fragment() {
	if (!IN_SHADOW_PASS && (lens_cut(VERTEX, FRAGCOORD.xy) || flies < 0.5 && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy))) { discard; }
	vec3 n = normalize(side);
	vec3 w = max(pow(abs(n), vec3(6.0)) - 0.002, vec3(0.0));
	w /= dot(w, vec3(1.0));
	vec3 dx = dFdx(at);
	vec3 dy = dFdy(at);
	float pixel = max(length(dx), length(dy));
	float fine = 1.0 - smoothstep(0.03, 0.2, pixel);

	float broad = world_patch(at.xz * 0.21 + at.y * 0.13);
	// At this size the cracks of the slab scan lie a metre and more apart, like the cross joints of a column.
	WorldScan coarse = world_stone(world_beds.z, at, dx, dy, w, 3.6, 0.0);
	WorldScan pores = world_stone(world_beds.y, at, dx, dy, w, 1.5, 0.0);
	vec3 grey = vec3(0.299, 0.587, 0.114);
	vec3 slab = coarse.ah.rgb / SLAB;
	vec3 crust = pores.ah.rgb / CRUST;
	slab = clamp(mix(vec3(dot(slab, grey)), slab, 0.3), 0.3, 2.0);
	crust = clamp(mix(vec3(dot(crust, grey)), crust, 0.3), 0.3, 2.0);
	vec3 grain = mix(vec3(1.0), slab, 0.5) * mix(vec3(1.0), crust, 0.3 * fine);

	float up = smoothstep(0.45, 0.85, n.y);
	float low = COLOR.a * (1.0 - smoothstep(0.2, 1.4, foot + 0.9 * (broad - 0.5)));
	float dust = clamp(COLOR.r * (0.35 + up) + 0.55 * up + 0.85 * low, 0.0, 1.0);
	// Water ran down here and there: a streak is a hand wide, never a whole column.
	float run = world_patch(vec2((at.x + at.z) * 4.3, at.y * 0.17));
	float rust = smoothstep(0.62, 0.86, run) * smoothstep(0.45, 0.75, broad) * (1.0 - up);
	vec3 rock = mix(mix(FRESH, RUST, 0.45 * rust), DUST, 0.85 * dust);
	// Every column has its own grey, and about every sixth is much paler or much darker than the rest.
	float tone = 0.64 + 0.72 * COLOR.g;
	tone *= 1.0 + 0.5 * smoothstep(0.735, 0.8, COLOR.g) - 0.45 * (1.0 - smoothstep(0.2, 0.265, COLOR.g));
	rock *= GAIN * grain * tone * (1.0 + FORM * dot(n, OPEN));

	vec3 lean = vec3(0.0);
	if (UV2.x > 0.0) {
		float rough = 0.05 * (pores.ah.a - 0.5);
		float edge = 0.5 * UV2.x - abs(UV.x) + rough;
		float joint = min(UV.y, UV2.y - UV.y) + rough;
		float near = 1.0 - smoothstep(0.02, 0.09, pixel);
		// A joint is a hair crack that often closes half way round, an edge is knocked round and pale.
		float open = smoothstep(0.38, 0.62, world_patch(vec2((at.x - at.z) * 1.3, (at.x + at.z) * 1.3 + at.y * 2.0)));
		rock *= 1.0 - 0.62 * near * open * (1.0 - smoothstep(0.003, 0.018 + pixel, joint));
		float worn = near * (1.0 - smoothstep(0.012, 0.075 + pixel, edge));
		rock *= 1.0 + 0.3 * worn;
		vec3 along = cross(WORLD_Y, n);
		float turn = sign(dFdx(UV.x) * dot(dx, along) + dFdy(UV.x) * dot(dy, along)) * sign(UV.x);
		lean = along * turn * worn * 0.75 * (1.0 - up);
	}
	float sky = COLOR.b;
	rock *= mix(0.58, 1.0, smoothstep(0.02, 0.55, sky));

	vec3 slope = coarse.slope + 0.6 * pores.slope;
	slope -= n * dot(n, slope);
	ALBEDO = rock * bleach;
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(n + lean + slope * mix(0.12, 0.34, fine)));
	ROUGHNESS = mix(0.72, 0.92, dust);
	SPECULAR = 0.36;
	AO = clamp(sky * 1.25, 0.16, 1.0);
	AO_LIGHT_AFFECT = 0.45;
}
