// Behind: res://assets/park/sinkhole_hole.gdshaderinc
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
vec3 facet = world_facet(p, face);
vec4 field = world_deposit_at(p);
vec4 masks = world_deposit_masks(p, field, 0.0);
Surface floor_scan = world_unseen(face);
if (world_soil_shows(face.y, 0.52, 0.18)) {
	floor_scan = world_ground(p, face, masks, 0.0);
}
Surface wall_scan = world_unseen(face);
if (world_rock_shows(face.y, 0.86, 0.18, floor_scan.occlusion)) {
	wall_scan = world_rock(p, face, 0.64, 0.0);
}
float rock = 1.0 - smoothstep(0.52, 0.86, face.y + 0.18 * (floor_scan.occlusion - wall_scan.occlusion));
ALBEDO = mix(floor_scan.albedo, wall_scan.albedo, rock);
NORMAL = normalize(mat3(VIEW_MATRIX) * mix(floor_scan.normal, wall_scan.normal, rock));
NORMAL_MAP = vec3(0.5, 0.5, 1.0);
NORMAL_MAP_DEPTH = 0.0;
ROUGHNESS = mix(floor_scan.roughness, wall_scan.roughness, rock);
SPECULAR = 0.32;
AO = mix(floor_scan.occlusion, wall_scan.occlusion, rock);
AO_LIGHT_AFFECT = 0.42;
float pixel = max(length(dFdx(p.xz)), length(dFdy(p.xz)));
// No joints on steep broken edges, where they would fold into sharp triangles.
basalt_joints(p.xz, pixel, smoothstep(0.78, 0.94, facet.y), ALBEDO, ROUGHNESS);
