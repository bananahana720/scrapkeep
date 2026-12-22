// Paint: res://assets/park/highdraft_surface.gdshaderinc
// Granite wherever people laid nothing over it. Canvas keeps the cloth the terrain material has drawn so far.
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
vec3 facet = world_facet(p, face);
vec4 cover = high_cover_at(p);
float hung = smoothstep(0.42, 0.58, cover.b);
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
