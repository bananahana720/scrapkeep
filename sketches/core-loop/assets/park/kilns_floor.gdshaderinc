// Paint: res://assets/park/kilns_paint.gdshaderinc
// The ground says which side is which before anything on it does: white salt to the west, scorched clay to the east,
// a cold ring of ash between. Bearings are from the middle of the yard.
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
// The same metres as "calm" of this park in park_defs.gd, which its cliffs take.
float calm = smoothstep(70.0, 230.0, -VERTEX.z);
vec3 facet = normalize(mix(world_facet(p, face), face, calm));
// How dark its cracks are (0.72 to 1, world_finish()) moves the line between ground and rock by 0.18 * 0.28 at most. Past that
// only one of the two is seen, so the other is not worked out.
Surface floor_scan = Surface(vec3(0.2), face, 0.95, 1.0);
if (facet.y > 0.449) {
	floor_scan = world_ground(p, face, world_deposit_masks(p, world_deposit_at(p), 0.0), 0.0);
}
Surface wall_scan = Surface(vec3(0.2), face, 0.95, 1.0);
bool bare = facet.y < 0.791;
if (bare && calm < 1.0) {
	wall_scan = world_rock(p, face, 0.64, 0.0);
}
if (bare && calm > 0.0) {
	vec3 flows = calm_layers(p, max(length(dFdx(p)), length(dFdy(p))), vec3(0.285, 0.255, 0.245), vec3(0.135, 0.125, 0.135));
	wall_scan = Surface(mix(wall_scan.albedo, flows, calm), normalize(mix(wall_scan.normal, face, calm)), mix(wall_scan.roughness, 0.95, calm), mix(wall_scan.occlusion, 1.0, calm));
}
float rock = 1.0 - smoothstep(0.50, 0.74, facet.y + 0.18 * (floor_scan.occlusion - wall_scan.occlusion));
ALBEDO = mix(floor_scan.albedo, wall_scan.albedo, rock);
NORMAL = normalize(mat3(VIEW_MATRIX) * mix(floor_scan.normal, wall_scan.normal, rock));
NORMAL_MAP = vec3(0.5, 0.5, 1.0);
NORMAL_MAP_DEPTH = 0.0;
ROUGHNESS = mix(floor_scan.roughness, wall_scan.roughness, rock);
SPECULAR = 0.3;
AO = mix(floor_scan.occlusion, wall_scan.occlusion, rock);
AO_LIGHT_AFFECT = 0.4;
vec2 kiln = v_vertex.xz;
float from_mid = length(kiln);
vec3 kiln_noise = texture(noise_texture, kiln * 0.011).rgb;
vec3 kiln_grain = texture(noise_texture, kiln * 0.093).rgb;
float flat_up = smoothstep(0.55, 0.92, normalize(w_normal).y);
float below = 1.0 - smoothstep(60.0, 130.0, kiln.y);
float rough_edge = 46.0 * (kiln_noise.r - 0.5);
float salt = smoothstep(26.0, 74.0, -kiln.x + rough_edge) * smoothstep(104.0, 138.0, from_mid + rough_edge * 0.4);
salt *= below * (1.0 - smoothstep(400.0, 470.0, from_mid));
float burnt = smoothstep(20.0, 110.0, kiln.x + rough_edge) * (1.0 - smoothstep(420.0, 480.0, from_mid));
vec3 clay = ALBEDO * (0.86 + 0.28 * kiln_noise.g);
vec3 white = vec3(0.70, 0.73, 0.75) * (0.82 + 0.26 * kiln_grain.g) * mix(0.62, 1.0, flat_up);
vec3 red_clay = mix(clay, vec3(0.30, 0.135, 0.085), 0.55) * (0.8 + 0.4 * kiln_grain.r);
vec3 soot = vec3(0.034, 0.030, 0.030) * (0.7 + 0.6 * kiln_grain.b);
vec3 ground_colour = mix(clay, red_clay, burnt);
ground_colour = mix(ground_colour, soot, burnt * smoothstep(0.52, 0.70, kiln_noise.b + 0.12 * kiln_grain.r) * 0.86);
ground_colour = mix(ground_colour, white, salt * (0.80 + 0.20 * kiln_noise.g));
float groove = (1.0 - smoothstep(9.5, 12.5, abs(from_mid - 215.0) + 2.0 * (kiln_grain.g - 0.5)));
vec3 ash = vec3(0.155, 0.152, 0.150) * (0.7 + 0.6 * kiln_grain.r);
ash = mix(ash, vec3(0.105, 0.125, 0.060), smoothstep(0.60, 0.74, kiln_noise.r + 0.16 * (kiln_grain.b - 0.5)) * 0.7);
ALBEDO = mix(ground_colour, ash, groove * flat_up * 0.88);
// Ash spilled out of the road's mouth: broad in the gap, a tip 20 m into the top yard.
vec2 mouth = vec2(-72.0, 375.0);
vec2 inward = vec2(0.79, 0.61);
float along = dot(kiln - mouth, inward);
float aside = abs(dot(kiln - mouth, vec2(-inward.y, inward.x)));
float spill = 1.0 - smoothstep(0.72, 1.0, aside / mix(12.0, 2.5, clamp((along + 2.0) / 30.0, 0.0, 1.0)) + 0.5 * (kiln_grain.g - 0.5));
spill *= smoothstep(-46.0, -34.0, along) * (1.0 - smoothstep(26.0, 31.0, along)) * smoothstep(84.0, 90.0, p.y) * flat_up;
ALBEDO = mix(ALBEDO, vec3(0.62, 0.61, 0.59) * (0.8 + 0.4 * kiln_grain.r), spill * 0.94);
ROUGHNESS = mix(ROUGHNESS, 0.97, max(max(groove, spill), salt * 0.6));
