// The baked haul wear is neutral. Copper and climb-face paint change hue.
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
float track = 1.0 - max(max(color_map.r, color_map.g), color_map.b);
float road = smoothstep(0.035, 0.29, track);
vec3 facet = world_facet(p, face);
vec4 field = world_deposit_at(p);
vec4 masks = world_deposit_masks(p, field, 0.63 * road);
// Rock above 55 degrees. Let individual rocks interrupt the foot of the cut.
float toe = 1.0 - smoothstep(0.0, 1.5, field.g);
Surface floor_scan = world_unseen(face);
if (world_soil_shows(facet.y, 0.48, 0.25)) {
	floor_scan = world_ground(p, face, masks, 0.0);
}
Surface wall_scan = world_unseen(face);
if (world_rock_shows(toe > 0.0 || facet.y < 0.6 ? facet.y : 2.0, 0.69, 0.25, floor_scan.occlusion)) {
	wall_scan = world_rock(p, face, 0.78, 0.0);
}
float bare = 1.0 - smoothstep(0.48, 0.69, facet.y + 0.25 * (floor_scan.occlusion - wall_scan.occlusion));
bare *= max(toe, 1.0 - smoothstep(0.48, 0.6, facet.y));
float copper = clamp((max(color_map.g, color_map.b) - color_map.r) * 2.6, 0.0, 1.0);
float recess = 1.0 - smoothstep(0.76, 0.96, wall_scan.occlusion);
vec3 ore = mix(wall_scan.albedo, vec3(0.095, 0.127, 0.099), 0.46 * copper * recess);
vec3 dust = mix(vec3(1.12, 0.99, 0.91), vec3(1.39, 1.31, 1.22), road);
vec3 wear = mix(color_map.rgb, vec3(0.94), copper);
ALBEDO = mix(floor_scan.albedo * dust * wear, ore, bare);
NORMAL = normalize(mat3(VIEW_MATRIX) * mix(floor_scan.normal, wall_scan.normal, bare));
NORMAL_MAP = vec3(0.5, 0.5, 1.0);
NORMAL_MAP_DEPTH = 0.0;
ROUGHNESS = mix(floor_scan.roughness, wall_scan.roughness, bare);
SPECULAR = 0.28;
AO = mix(floor_scan.occlusion, wall_scan.occlusion, bare);
AO_LIGHT_AFFECT = 0.38;
