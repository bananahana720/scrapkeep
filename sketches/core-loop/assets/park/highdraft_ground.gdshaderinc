// Paint: res://assets/park/highdraft_surface.gdshaderinc
// Granite wherever people laid nothing over it. Canvas keeps the cloth the terrain material has drawn so far.
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
vec3 facet = world_facet(p, face);
vec4 cover = high_cover_at(p);
float hung = smoothstep(0.42, 0.58, cover.b);
if (hung > 0.5 && face.y < 0.35) {
	// Under a slung sheet there is only air. Its side is a hem that hangs down between the lacings.
	float edge_y = 0.0;
	for (int i = 0; i < 9; i++) {
		vec2 near = round(UV) + vec2(float(i % 3), float(i / 3)) - 1.0;
		edge_y = max(edge_y, texelFetch(_height_maps, get_index_coord(near, SKIP_PASS), 0).r);
	}
	vec2 way = normalize(vec2(-face.z, face.x) + 1.0e-4);
	float along = dot(p.xz, way);
	float hem = 2.2 + 1.3 * (1.0 - abs(sin(along * 0.3927))) + 0.5 * world_patch(vec2(along * 0.31, 3.7));
	if (edge_y - p.y > hem) { discard; }
}
if (hung < 1.0) {
	Surface top = high_ground(p, face);
	float bank = 1.0 - smoothstep(0.50, 0.78, facet.y + 0.1 * (top.occlusion - 0.86));
	if (bank > 0.0) {
		Surface wall = high_rock(p, face, 0.8, 0.0, p);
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
