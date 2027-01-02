// The bed of a wash dries from the outside in. The last trickle leaves
// cracked silt. The heavier pebbles stop in bars just above it.
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
vec3 facet = world_facet(p, face);
vec4 field = world_deposit_at(p);
float wear = smoothstep(0.035, 0.29, 1.0 - max(color_map.r, max(color_map.g, color_map.b)));
vec4 masks = world_deposit_masks(p, field, 0.63 * wear);
float grain = world_patch(p.xz * 2.1);
float bar = world_patch(p.xz * vec2(0.25, 0.16));
float shore = field.a + 1.86 * (bar - 0.5) + 0.71 * (grain - 0.5);
float slope = smoothstep(0.08, 0.38, field.b);
float channel = 1.0 - smoothstep(3.5, 8.5, shore);
float silt = (1.0 - smoothstep(0.32, 1.94, shore)) * (1.0 - slope);
float pebbles = channel * (1.0 - silt) * (0.4 + 0.47 * bar + 0.23 * grain);
masks.a = max(masks.a, silt);
masks.g = max(masks.g, pebbles);
float damp = (1.0 - smoothstep(0.37, 3.75, shore)) * (0.57 + 0.24 * bar) * (1.0 - masks.r);
Surface floor_scan = world_unseen(face);
if (world_soil_shows(facet.y, 0.48, 0.24)) {
	floor_scan = world_ground(p, face, masks, damp);
}
// Follow the wash onto the wall where the ground in front of it flattens.
// water_marks in the shared finish supplies the weir's wet line and lime.
vec4 apron = world_deposit_at(p + vec3(face.x, 0.0, face.z) * 4.0);
float toe = (1.0 - smoothstep(0.12, 0.56, apron.b)) * (1.0 - smoothstep(1.5, 6.0, apron.a));
Surface wall_scan = world_unseen(face);
if (world_rock_shows(facet.y, 0.75, 0.24, floor_scan.occlusion)) {
	wall_scan = world_rock(p, face, 0.67, toe * (0.36 + 0.27 * bar));
}
float bank = 1.0 - smoothstep(0.48, 0.75, facet.y + 0.24 * (floor_scan.occlusion - wall_scan.occlusion));
vec3 dust = mix(vec3(1.04, 1.0, 0.95), vec3(1.34, 1.26, 1.18), wear);
float paint = smoothstep(0.04, 0.28, max(color_map.g, color_map.b) - color_map.r);
vec3 tread = floor_scan.albedo * dust * mix(color_map.rgb, vec3(0.94), paint);
ALBEDO = mix(tread, wall_scan.albedo, bank);
NORMAL = normalize(mat3(VIEW_MATRIX) * mix(floor_scan.normal, wall_scan.normal, bank));
NORMAL_MAP = vec3(0.5, 0.5, 1.0);
NORMAL_MAP_DEPTH = 0.0;
ROUGHNESS = mix(floor_scan.roughness, wall_scan.roughness, bank);
SPECULAR = 0.28;
AO = mix(floor_scan.occlusion, wall_scan.occlusion, bank);
AO_LIGHT_AFFECT = 0.38;
// The damp shore shines a little under the sky, see GROUND_ONCE in park_terrain.gd.
#define GROUND_MIRROR(n, roughness) roughness = mix(roughness, 0.32, damp)
