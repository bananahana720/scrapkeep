shader_type spatial;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Rock of the basalt_cliff_* pieces. The columns, their joints and their breaks are in the mesh, so nothing here
// draws a pattern of its own: the shared scans give the grain, the mesh says where an edge or a joint runs.
//   COLOR  r dust and soil, g tone of the drum, b open sky
//   UV     place on a column's side in metres, x from its middle, y from the joint below
//   UV2    that side's width and height, 0 on the far mesh

varying vec3 at;
varying vec3 side;

// The warm shade of the cave takes most of the blue out again: this comes out as dark blue-grey.
const vec3 FRESH = vec3(0.202, 0.268, 0.356);
const vec3 BROKEN = vec3(0.600, 0.655, 0.700);
const vec3 RUST = vec3(0.235, 0.128, 0.066);
// The cliff stands in even shade, where every side of a column would come out alike. The great room opens to this side,
// so the sides that look there are paler.
const vec3 OPEN = vec3(0.78, 0.36, 0.51);
const float FORM = 0.42;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	side = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(side);
	vec3 w = max(pow(abs(n), vec3(6.0)) - 0.002, vec3(0.0));
	w /= dot(w, vec3(1.0));
	vec3 dx = dFdx(at);
	vec3 dy = dFdy(at);
	float pixel = max(length(dx), length(dy));
	float fine = 1.0 - smoothstep(0.03, 0.2, pixel);

	float broad = world_patch(at.xz * 0.21 + at.y * 0.13);
	WorldScan coarse = world_stone(world_beds.y, at, dx, dy, w, 3.1, broad);
	WorldScan pores = world_stone(world_beds.z, at, dx, dy, w, 1.2, 0.0);
	vec3 grey = vec3(0.299, 0.587, 0.114);
	float grain = clamp(dot(coarse.ah.rgb, grey) * 2.6, 0.5, 1.45) * mix(1.0, clamp(dot(pores.ah.rgb, grey) * 3.4, 0.6, 1.4), fine);

	float up = smoothstep(0.45, 0.85, n.y);
	float dust = clamp(COLOR.r * (0.35 + up) + 0.42 * up, 0.0, 1.0);
	// Water ran down here and there: a streak is a hand wide, never a whole column.
	float run = world_patch(vec2((at.x + at.z) * 4.3, at.y * 0.17));
	float rust = smoothstep(0.62, 0.86, run) * smoothstep(0.45, 0.75, broad) * (1.0 - up);
	vec3 rock = mix(mix(FRESH, RUST, 0.45 * rust), BROKEN, 0.85 * dust);
	rock *= grain * (0.55 + 0.90 * COLOR.g) * (1.0 + FORM * dot(n, OPEN));

	vec3 lean = vec3(0.0);
	if (UV2.x > 0.0) {
		float rough = 0.05 * (pores.ah.a - 0.5);
		float edge = 0.5 * UV2.x - abs(UV.x) + rough;
		float joint = min(UV.y, UV2.y - UV.y) + rough;
		float near = 1.0 - smoothstep(0.02, 0.09, pixel);
		// A joint is a hair crack that often closes half way round, an edge is knocked round and pale.
		float open = smoothstep(0.38, 0.62, world_patch(vec2((at.x - at.z) * 1.3, (at.x + at.z) * 1.3 + at.y * 2.0)));
		rock *= 1.0 - 0.36 * near * open * (1.0 - smoothstep(0.003, 0.018 + pixel, joint));
		float worn = near * (1.0 - smoothstep(0.012, 0.075 + pixel, edge));
		rock *= 1.0 + 0.5 * worn;
		vec3 along = cross(WORLD_Y, n);
		float turn = sign(dFdx(UV.x) * dot(dx, along) + dFdy(UV.x) * dot(dy, along)) * sign(UV.x);
		lean = along * turn * worn * 0.75 * (1.0 - up);
	}
	float sky = COLOR.b;
	rock *= mix(0.58, 1.0, smoothstep(0.02, 0.55, sky));

	vec3 slope = coarse.slope + 0.6 * pores.slope;
	slope -= n * dot(n, slope);
	ALBEDO = rock;
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(n + lean + slope * mix(0.18, 0.62, fine)));
	ROUGHNESS = mix(0.72, 0.92, dust);
	SPECULAR = 0.36;
	AO = clamp(sky * 1.25, 0.16, 1.0);
	AO_LIGHT_AFFECT = 0.45;
}
