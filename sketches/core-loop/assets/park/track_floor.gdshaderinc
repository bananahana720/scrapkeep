// The valley the great ball rolls round: old grey lava for walls, and between them burnt clay. The colour of the ground says
// what it is, from above too: the roads are trodden pale, and salt lies in the low ground and in
// a line at each height where the water stood for a while. The clay is ochre, deeper the higher it lies, and never red: that
// is the colour of a warning.
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
vec3 facet = world_facet(p, face);
vec4 masks = world_deposit_masks(p, world_deposit_at(p), 0.0);
Surface floor_scan = world_unseen(face);
if (world_soil_shows(facet.y, 0.62, 0.16)) {
	floor_scan = world_ground(p, face, masks, 0.0);
}
Surface wall_scan = world_unseen(face);
if (world_rock_shows(facet.y, 0.82, 0.16, floor_scan.occlusion)) {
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
float patchy = smoothstep(-0.14, 0.14, broad.r - mean.r + 0.4 * (grain.g - mean.g));
float high = smoothstep(6.0, 78.0, p.y);
vec3 clay = mix(vec3(0.350, 0.250, 0.145), vec3(0.325, 0.190, 0.082), high) * mix(0.80, 1.06, patchy);
float trodden = smoothstep(0.035, 0.29, 1.0 - max(color_map.r, max(color_map.g, color_map.b)));
vec3 ground_colour = clay * clamp(0.45 + 1.9 * floor_value, 0.5, 1.35) * (0.9 + 0.2 * grain.b);
// The water sank in steps. Its line is as thick as it stood deep there, so it is thin on a bank and broad on a flat.
float stood = p.y + 3.0 * (broad.g - mean.g) + 0.8 * (grain.r - mean.r);
float step_m = abs(fract(stood / 11.0) - 0.5) * 11.0;
float sees_m = max(fwidth(stood), 0.05);
float salt = (1.0 - smoothstep(0.15, 0.42 + sees_m, step_m)) * min(1.0, 0.6 / sees_m) * smoothstep(-0.07, 0.05, broad.b - mean.b + 0.5 * (grain.g - mean.g));
salt *= 1.0 - smoothstep(30.0, 54.0, p.y);
salt = max(salt, level * smoothstep(0.0, 0.06, broad.b - mean.b + 0.06 * (grain.r - mean.r)) * (1.0 - smoothstep(14.0, 26.0, p.y)));
ground_colour = mix(ground_colour, vec3(0.56, 0.52, 0.46) * (0.82 + 0.3 * grain.g), clamp(salt, 0.0, 1.0) * 0.6);
ground_colour = mix(ground_colour, vec3(0.54, 0.41, 0.28) * clamp(0.45 + 1.9 * floor_value, 0.6, 1.25), trodden * 0.8);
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
