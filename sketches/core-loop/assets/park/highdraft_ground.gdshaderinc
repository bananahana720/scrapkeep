// Paint: res://assets/park/highdraft_surface.gdshaderinc
// Granite wherever people laid nothing over it. Canvas keeps the cloth the terrain material has drawn so far.
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
vec3 facet = world_facet(p, face);
vec4 cover = high_cover_at(p);
float hung = smoothstep(0.42, 0.58, cover.b);
if (hung > 0.5 && facet.y < 0.35) {
	// Under a slung sheet there is only air. Its side is a hem that hangs down between the lacings. Further away the
	// side is drawn as wide as a coarse cell, so the edge is looked for uphill as well as around.
	vec2 way = normalize(vec2(-facet.z, facet.x) + 1.0e-4);
	vec2 uphill = vec2(-way.y, way.x) * _vertex_density;
	float edge_y = 0.0;
	for (int i = 0; i < 13; i++) {
		vec2 near = i < 9 ? vec2(float(i % 3), float(i / 3)) - 1.0 : uphill * exp2(float(i - 8));
		edge_y = max(edge_y, texelFetch(_height_maps, get_index_coord(round(UV) + near, SKIP_PASS), 0).r);
	}
	float along = dot(p.xz, way);
	float hem = 2.2 + 1.3 * (1.0 - abs(sin(along * 0.3927))) + 0.5 * world_patch(vec2(along * 0.31, 3.7));
	if (edge_y - p.y > hem) { discard; }
}
if (hung > 0.0) {
	// Linen the storms have soaked. Of the cloth drawn so far only seams, patches and dirt stay, not its dyes. Darker
	// than the sails, so lightning stands out on it, and light enough that the shadow of a ball shows. The wet gathers
	// toward the bottom of the sag, water stands where it is level.
	float drawn = dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722));
	vec2 on = p.xz;
	// The cloth is drawn from above, so on the hem it would smear into bars. The hem is laid out from the side instead.
	float hem_side = 1.0 - smoothstep(0.35, 0.60, facet.y);
	if (hem_side > 0.0) {
		vec2 side = normalize(vec2(-facet.z, facet.x) + 1.0e-4);
		vec2 hem_at = vec2(dot(p.xz, side), p.y);
		drawn = mix(drawn, 0.34 + 0.10 * world_patch(hem_at * vec2(1.9, 0.5)) + 0.05 * world_patch(hem_at * 7.0), hem_side);
		on = mix(on, hem_at, step(0.5, hem_side));
	}
	float damp = high_canvas_damp(on);
	float low = smoothstep(0.90, 0.995, face.y);
	float water = high_canvas_water(face, damp);
	vec3 linen = vec3(0.770, 0.716, 0.632) * clamp(drawn / 0.42, 0.10, 1.5) * mix(0.84, 1.14, damp) * mix(1.0, 0.84, low);
	linen *= mix(1.0, 0.66, water);
	// The hem is of the same tan canvas as the strips laced along the rim.
	linen *= mix(vec3(1.0), vec3(0.74, 0.69, 0.57), hem_side);
	ROUGHNESS = mix(ROUGHNESS, mix(0.90, 0.32, water), hung);
	ALBEDO = mix(ALBEDO, linen, hung);
	NORMAL_MAP = mix(NORMAL_MAP, vec3(0.5, 0.5, 1.0), hung * hem_side);
	NORMAL = normalize(mix(NORMAL, mat3(VIEW_MATRIX) * facet, hung * hem_side));
}
if (hung < 1.0) {
	Surface top = high_ground(p, face);
	// Nothing loose stays on a slope of more than some 35 degrees, there the bare rock of the walls goes on.
	float bank = 1.0 - smoothstep(0.78, 0.89, facet.y + 0.1 * (top.occlusion - 0.86));
	if (bank > 0.0) {
		// Turf holds here and there on such a slope, it never covers it.
		float tufts = 0.8 * smoothstep(0.60, 0.76, 0.65 * world_patch(p.xz / 5.3 + 2.9) + 0.35 * world_patch(p.xz * 0.9));
		Surface wall = high_rock(p, face, tufts, 0.0, p);
		top.albedo = mix(top.albedo, wall.albedo, bank);
		top.normal = mix(top.normal, wall.normal, bank);
		top.roughness = mix(top.roughness, wall.roughness, bank);
		top.occlusion = mix(top.occlusion, wall.occlusion, bank);
	}
	ALBEDO = mix(top.albedo, ALBEDO, hung);
	NORMAL = normalize(mix(mat3(VIEW_MATRIX) * top.normal, NORMAL, hung));
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), NORMAL_MAP, hung);
	NORMAL_MAP_DEPTH *= hung;
	ROUGHNESS = mix(top.roughness, ROUGHNESS, hung);
	SPECULAR = mix(0.28, SPECULAR, hung);
	AO = mix(top.occlusion, AO, hung);
	AO_LIGHT_AFFECT = 0.38;
}
// Water on the canvas mirrors the sky by the plain roughness, see GROUND_ONCE in park_terrain.gd.
#define GROUND_MIRROR(n, roughness) roughness = high_canvas_gloss(p, n, hung, roughness)
