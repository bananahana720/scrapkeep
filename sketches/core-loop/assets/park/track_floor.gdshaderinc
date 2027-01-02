// The valley the great ball rolls round: old grey lava for walls, and between them pale clay, trodden hard where it is level and
// washed into tongues where it is not. White salt lies in the bottoms, where the night's water stood last.
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
vec3 facet = world_facet(p, face);
// How dark its cracks are (0.72 to 1, world_finish()) moves the line between ground and rock by 0.16 * 0.28 at most. Past that
// only one of the two is seen, so the other is not worked out.
Surface floor_scan = Surface(vec3(0.2), face, 0.95, 1.0);
if (facet.y > 0.575) {
	floor_scan = world_ground(p, face, world_deposit_masks(p, world_deposit_at(p), 0.0), 0.0);
}
Surface wall_scan = Surface(vec3(0.2), face, 0.95, 1.0);
if (facet.y < 0.865) {
	wall_scan = world_rock(p, face, 0.64, 0.0);
}
float rock = 1.0 - smoothstep(0.62, 0.82, facet.y + 0.16 * (floor_scan.occlusion - wall_scan.occlusion));
vec3 broad = texture(noise_texture, p.xz * 0.0083).rgb;
vec3 grain = texture(noise_texture, p.xz * 0.071).rgb;
// Read against its own mean, so it falls the same however the picture is stored.
vec3 mean = textureLod(noise_texture, vec2(0.5), 12.0).rgb;
float level = smoothstep(0.955, 0.995, face.y);
// The scans give the relief. Their own reds are taken down to what this clay and this lava are.
float floor_value = dot(floor_scan.albedo, vec3(0.30, 0.59, 0.11));
float wall_value = dot(wall_scan.albedo, vec3(0.30, 0.59, 0.11));
vec3 clay = mix(vec3(0.185, 0.128, 0.084), vec3(0.310, 0.232, 0.160), smoothstep(-0.14, 0.14, broad.r - mean.r + 0.4 * (grain.g - mean.g)));
clay = mix(clay * vec3(0.72, 0.68, 0.66), clay, level);
vec3 ground_colour = clay * clamp(0.45 + 1.9 * floor_value, 0.5, 1.35) * (0.9 + 0.2 * grain.b);
float salt = level * smoothstep(0.025, 0.055, broad.b - mean.b + 0.06 * (grain.r - mean.r)) * (1.0 - smoothstep(48.0, 74.0, p.y));
ground_colour = mix(ground_colour, vec3(0.46, 0.45, 0.42) * (0.82 + 0.3 * grain.g), salt * 0.65);
vec3 lava = mix(vec3(0.115, 0.112, 0.118), vec3(0.205, 0.190, 0.180), smoothstep(-0.12, 0.12, broad.g - mean.g)) * clamp(0.35 + 2.4 * wall_value, 0.4, 1.7);
// Clay dust stays on every ledge of the wall.
lava = mix(lava, clay * 0.62, smoothstep(0.42, 0.74, facet.y) * 0.55);
ALBEDO = mix(ground_colour, lava, rock);
NORMAL = normalize(mat3(VIEW_MATRIX) * mix(floor_scan.normal, wall_scan.normal, rock));
NORMAL_MAP = vec3(0.5, 0.5, 1.0);
NORMAL_MAP_DEPTH = 0.0;
ROUGHNESS = mix(mix(floor_scan.roughness, 0.72, level * 0.5), wall_scan.roughness, rock);
SPECULAR = 0.3;
AO = mix(floor_scan.occlusion, wall_scan.occlusion, rock);
AO_LIGHT_AFFECT = 0.4;
