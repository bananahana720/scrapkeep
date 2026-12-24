// The granite of the Crown's spire, whole and in halves: the stone of the walls, but cut fresh in places.
#ifndef SCRAPKEEP_CROWN_GRANITE
#define SCRAPKEEP_CROWN_GRANITE
#include "res://assets/park/highdraft_surface.gdshaderinc"

// `rest` is the place in the stone itself, so the grain stays put when it falls. `mark` holds in red how fresh the break
// is, in green the water under a ledge, in blue how deep it lies in a hollow.
WorldScan crown_granite(vec3 rest, vec3 facet, vec3 mark, vec3 dx, vec3 dy, float pixel) {
	vec3 w = max(pow(abs(facet), vec3(7.0)) - 0.002, vec3(0.0));
	w /= dot(w, vec3(1.0));
	float along = rest.x + rest.z;
	float fold = world_patch(vec2(along / 27.0 + 4.0, rest.y / 41.0));
	float cut = world_patch(vec2((rest.x - rest.z) / 9.0 + 9.0, rest.y / 13.0));
	float fine = world_patch(vec2(along, rest.y) * 0.9);

	WorldScan s = world_stone(HIGH_FACE, rest, dx, dy, w, 20.0, cut);
	s.ah.rgb = HIGH_GREY * high_tone(s.ah.rgb, vec3(0.305, 0.276, 0.239), 0.6);
	float near = 1.0 - smoothstep(0.012, 0.06, pixel);
	if (near > 0.0) {
		WorldScan grain = world_stone(HIGH_GRAIN, rest, dx, dy, w, 2.0, cut);
		s.ah.rgb *= mix(vec3(1.0), high_tone(grain.ah.rgb, vec3(0.150, 0.111, 0.077), 0.35), 0.8 * near);
		s.slope = s.slope * 0.85 + grain.slope * 0.5 * near;
	}
	s.ah.rgb *= 0.84 + 0.18 * fold + 0.14 * cut;

	// Old faces have gone grey, a new break is pale.
	float fresh = smoothstep(0.30, 0.62, mark.r + 0.10 * (fine - 0.5));
	float old = 1.0 - smoothstep(0.0, 0.34, mark.r);
	s.ah.rgb *= mix(mix(vec3(1.0), vec3(0.88, 0.90, 0.92), old), vec3(1.36, 1.33, 1.28), fresh);

	// Lichen needs age.
	float crust = smoothstep(0.55, 0.8, 0.6 * cut + 0.4 * fine) * smoothstep(-0.1, 0.5, facet.y) * (1.0 - fresh);
	if (crust > 0.0) {
		WorldScan lichen = world_stone(HIGH_LICHEN, rest, dx, dy, w, 3.0, cut);
		lichen.ah.rgb = high_tone(lichen.ah.rgb, vec3(1.0), 0.6) * vec3(1.55, 1.5, 1.42);
		s = world_blend(s, lichen, 0.55 * crust);
	}
	// Water runs over the rim of a ledge and leaves dark tongues on the wall below it.
	float run = 0.55 * world_patch(vec2(along / 1.3, rest.y / 26.0)) + 0.45 * world_patch(vec2(along / 0.5, rest.y / 12.0) + 7.7);
	float wet = mark.g * (1.0 - smoothstep(0.35, 0.75, facet.y));
	float streak = smoothstep(0.78 - 0.45 * wet, 0.98 - 0.45 * wet, run + 0.12) * smoothstep(0.05, 0.3, wet);
	s.ah.rgb *= mix(vec3(1.0), vec3(0.46, 0.455, 0.47), 0.85 * streak);
	return s;
}

// Moss and dirt climb the lowest blocks in tongues of their own height, the low places of the stone first. `up` is the
// height over the ground, `plate` 1 on flat stone that only a hem of it reaches.
WorldScan crown_foot(WorldScan s, vec3 rest, vec3 n, vec3 facet, float hollow, float up, float plate, vec3 dx, vec3 dy) {
	if (up >= 2.4) {
		return s;
	}
	bool flat_top = facet.y > 0.7;
	bool sideways = abs(n.x) > abs(n.z);
	vec2 on = flat_top ? rest.xz : (sideways ? rest.zy : rest.xy);
	vec2 on_dx = flat_top ? dx.xz : (sideways ? dx.zy : dx.xy);
	vec2 on_dy = flat_top ? dy.xz : (sideways ? dy.zy : dy.xy);
	float wave = world_patch(rest.xz / 2.3 + 3.0);
	float grit = world_patch(on * 2.6 + 5.0);
	float reach = mix(0.25 + 1.6 * smoothstep(0.35, 0.80, wave), 0.12, plate);
	float level = up / reach + 1.1 * (s.ah.a - 0.5) + 0.9 * (grit - 0.5) - 0.35 * hollow;
	float dirt = 1.0 - smoothstep(0.35, 1.45, level);
	s.ah.rgb *= mix(vec3(1.0), vec3(0.60, 0.51, 0.39), 0.85 * dirt);
	float moss = (1.0 - smoothstep(0.20, 0.75, level)) * smoothstep(0.30, 0.62, 0.6 * grit + 0.4 * wave + 0.12 * facet.y);
	moss *= mix(1.0, 0.7 * smoothstep(0.55, 0.75, wave), plate);
	WorldScan grass = world_cut(HIGH_TURF, on / 2.51, on_dx / 2.51, on_dy / 2.51, sideways && !flat_top ? WORLD_Z : WORLD_X, flat_top ? WORLD_Z : WORLD_Y, wave);
	grass.ah.rgb = mix(vec3(0.200, 0.165, 0.070), vec3(0.110, 0.126, 0.040), wave) * high_tone(grass.ah.rgb, vec3(0.144, 0.108, 0.042), 0.55);
	s = world_blend(s, grass, 0.9 * moss);
	return s;
}

#endif
