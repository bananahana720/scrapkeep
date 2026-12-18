// The erosion tile packs broad folds in red, broken stone in green and
// sand with quartz chips in blue. Read it in metres, across region edges.
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
float bank = 1.0 - smoothstep(0.65, 0.96, face.y);
float detail = 1.0 - smoothstep(48.0, 240.0, v_vertex_xz_dist);
vec2 shelf = p.xz + vec2(0.31, -0.24) * p.y;
float fold = texture(noise_texture, shelf * 0.0053).r;
float eddy = texture(noise_texture, shelf.yx * 0.018 + 0.63).r;
vec3 floor_tile = texture(noise_texture, shelf * 0.084 + vec2(eddy, fold) * 0.43).rgb;
vec2 crosswind = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * shelf;
vec3 gravel = texture(noise_texture, crosswind * 0.174 + 0.082 * floor_tile.r).rgb;

// The same slanted beds sweep wide on the flats and pinch into ledges on banks.
vec3 dip = vec3(0.149, 1.0, -0.087);
float bed = dot(p, dip) + 3.35 * fold + 1.49 * eddy
		+ 0.275 * floor_tile.r + 0.062 * gravel.r;
vec2 rock_scale = vec2(0.075, 0.108);
vec2 offset = vec2(0.048 * eddy, 0.031 * floor_tile.r);
// The wash floor needs neither of the two vertical rock projections.
vec2 uv_x = vec2(p.x, bed) * rock_scale + offset;
vec2 uv_z = vec2(p.z, bed) * rock_scale + offset;
vec4 grad_x = vec4(dFdx(uv_x), dFdy(uv_x));
vec4 grad_z = vec4(dFdx(uv_z), dFdy(uv_z));
float axis_blend = smoothstep(0.25, 0.85, abs(face.x));
vec3 bank_tile = vec3(0.5);
if (face.y < 0.9999) {
	if (axis_blend < 1.0) {
		bank_tile = textureGrad(noise_texture, uv_x, grad_x.xy, grad_x.zw).rgb;
	}
	if (axis_blend > 0.0) {
		bank_tile = mix(bank_tile, textureGrad(noise_texture, uv_z, grad_z.xy, grad_z.zw).rgb, axis_blend);
	}
}
float chip = mix(floor_tile.g, bank_tile.g, bank);
float layer = bed * 0.325 + 0.15 * sin(bed * 0.83 + fold * 3.0) + 0.13 * chip;
float width = fwidth(layer);
float edge = abs(fract(layer + 0.5) - 0.5);
float cleft = (1.0 - smoothstep(0.009, 0.037 + width, edge))
		* (1.0 - smoothstep(0.035, 0.22, width));
float ledge = smoothstep(0.57, 0.94, cos((layer - 0.09) * TAU));
float mineral = 0.5 + 0.5 * sin(bed * 0.63 + fold * 5.7 + 0.53 * sin(bed * 1.19));
float seam = smoothstep(0.64, 0.78, mineral + chip * 0.12) * (1.0 - smoothstep(0.80, 0.92, mineral));
float stain = smoothstep(0.44, 0.84, 0.7 * bank_tile.r + 0.3 * eddy);
vec3 oxide = mix(vec3(0.227, 0.065, 0.044), vec3(0.63, 0.231, 0.120), mineral);
vec3 rock = mix(oxide, vec3(0.93, 0.627, 0.384), seam * (0.28 + 0.64 * fold));
rock = mix(rock, vec3(0.092, 0.065, 0.085), bank * stain * 0.57);
rock *= max(0.12, 0.86 + 0.23 * ledge - 0.52 * cleft + 1.44 * (chip - 0.47));

// Windblown sand settles in the low bands, leaving broad sweeps of bedrock.
float sand_depth = 0.14 * fold + 0.23 * eddy + 0.28 * floor_tile.r + 0.16 * gravel.r + 0.19 * (1.0 - mineral);
float dust = smoothstep(0.34, 0.65, sand_depth);
vec3 sand = mix(vec3(0.53, 0.254, 0.119), vec3(0.94, 0.666, 0.401), dust);
float drift = smoothstep(0.29, 0.69, 0.64 * eddy + 0.36 * floor_tile.r);
vec3 silt = texture(noise_texture, crosswind.yx * vec2(0.18, 0.27) + 0.09 * floor_tile.r).rgb;
float grain = mix(gravel.b, floor_tile.b, drift);
float chips = smoothstep(0.47, 0.63, 0.68 * silt.g + 0.32 * gravel.r);
sand *= max(0.23, 1.0 + (grain - 0.5) * mix(0.53, 1.93, drift) + detail * (silt.b - 0.50) * 1.29);
// Ragged fans of broken bedrock reach into the sand ahead of each steep wall.
float fan = smoothstep(0.36, 0.80, v_scarp + 0.63 * (floor_tile.r - 0.5) + 0.32 * (gravel.r - 0.5));
float bare = max(max(bank, fan * 0.88), 0.86 * (1.0 - smoothstep(0.36, 0.54, sand_depth)));
// Blend exposed rock into loose warm ochre sediment across slope breaks so stone seats naturally.
float slope_break = (1.0 - smoothstep(0.28, 0.72, bank)) * smoothstep(0.08, 0.46, bank);
float talus_sand = smoothstep(0.26, 0.72, drift * 0.65 + gravel.b * 0.35 + slope_break * 0.35);
rock *= 1.0 + fan * (0.86 * (floor_tile.g - 0.5) - 0.06);
// Hard plate edges cross the softer wind streaks. Sand fills the deepest
// cracks, leaving a pale crumbly line at the exposed lip of each flake.
// The top face of a slab breaks across the bedding planes. Offset the long
// joints by the folds underneath, so the cut does not tile up a bank.
vec2 joints = vec2(0.056 * shelf.x - 0.036 * shelf.y, 0.033 * shelf.x + 0.042 * shelf.y);
float plate = texture(noise_texture, joints + vec2(fold, eddy) * 0.34 + floor_tile.r * 0.034).g;
float flakes = mix(plate, chip, 0.16 + 0.50 * bank) + 0.12 * (gravel.g - 0.46);
float aa = min(0.13, fwidth(flakes));
float cuts = (1.0 - smoothstep(0.215, 0.34 + aa, flakes)) * detail;
float rim = (1.0 - smoothstep(0.014, 0.048 + aa, abs(flakes - 0.357))) * detail;
// Crisp stepped bedding ledges along canyon walls and steep downhill rock faces.
float step_edge = (1.0 - smoothstep(0.015, 0.11 + width * 1.1, edge)) * (1.0 - smoothstep(0.04, 0.24, width));
rock *= max(0.26, 1.0 - 0.74 * cuts - 0.34 * step_edge * bank + 0.24 * rim + (gravel.g - 0.47) * 0.80);
rock += vec3(0.32, 0.20, 0.11) * rim * smoothstep(0.34, 0.64, eddy + 0.17 * silt.b);
vec3 stone = mix(sand, rock, bare * (1.0 - slope_break * talus_sand * 0.48));
stone = mix(stone, rock * (0.37 + 1.24 * silt.r), chips * detail * (0.62 + 0.34 * fan));
float quartz = smoothstep(0.548, 0.72, 0.46 * silt.b + 0.54 * gravel.g);
stone += vec3(0.27, 0.159, 0.087) * quartz * detail * (0.45 + chips);
// Moisture darkens the low, broken banks. Salt dries above the high-water line.
float mark = p.y + 1.61 * (floor_tile.r - 0.48) + 0.49 * (silt.g - 0.45);
float seep = (1.0 - smoothstep(-1.7, 1.34, mark)) * v_scarp;
stone *= mix(vec3(1.0), vec3(0.34, 0.48, 0.58), seep);
stone += vec3(0.24, 0.17, 0.072) * v_scarp * chips * (1.0 - smoothstep(0.08, 0.47, abs(mark - 0.54)));
vec3 distant = mix(vec3(0.545, 0.31, 0.21), vec3(0.35, 0.18, 0.16), bank);
vec3 tint = mix(color_map.rgb, sqrt(color_map.rgb), bank * 0.57);
float sunward = smoothstep(0.04, 0.88, dot(face, vec3(-0.54, 0.66, -0.52)));
// Soften distant atmospheric contrast so foreground slopes stay crisp against far banks.
float air_fade = smoothstep(105.0, 340.0, v_vertex_xz_dist) * 0.38;
vec3 air_tint = mix(vec3(0.42, 0.50, 0.58), vec3(0.76, 0.58, 0.44), sunward * 0.55);
vec3 base_alb = mix(distant, stone, 0.49 + 0.51 * detail) * tint * mix(vec3(1.0), macrov, 0.60);
base_alb *= mix(vec3(0.74, 0.78, 0.88), vec3(1.10, 1.04, 0.96), sunward);
ALBEDO = mix(base_alb, air_tint, air_fade);
EMISSION = stone * vec3(0.28, 0.175, 0.088) * sunward * (0.55 + 0.45 * bare) * (1.0 - air_fade * 0.7)
		+ air_tint * air_fade * 0.22;
ROUGHNESS = mix(0.90, 0.68 + 0.17 * chip, bare) - 0.31 * seep;
SPECULAR = 0.27;
AO = clamp(1.0 - (0.44 * cleft + 0.32 * cuts + 0.26 * step_edge * bank) * bare, 0.40, 1.0);
AO_LIGHT_AFFECT = 0.46;

// Tilt only the lighting normal across each shelf. Leave the profile and
// the ball's contact points on the same unmodified height field.
vec3 rise = dip - face * dot(dip, face);
float bevel = sin((layer - 0.04) * TAU) * (0.14 + 0.28 * ledge);
vec3 flute = cross(face, vec3(0.0, 1.0, 0.0)) * (bank_tile.r - 0.5);
// Derive the grain normal in metres, independent of the slope and camera.
float relief = 0.028 * grain + 0.032 * silt.b + 0.072 * gravel.g
		+ bare * (0.155 * chip + 0.125 * plate - 0.095 * cuts - 0.095 * cleft + 0.022 * rim);
vec3 dx_m = dFdx(VERTEX);
vec3 dy_m = dFdy(VERTEX);
vec3 right = cross(dy_m, NORMAL);
vec3 forward = cross(NORMAL, dx_m);
float area = dot(dx_m, right);
vec3 slope = (right * dFdx(relief) + forward * dFdy(relief)) * (sign(area) / max(abs(area), 0.00001));
slope *= inversesqrt(1.0 + dot(slope, slope) * 2.75);
NORMAL = normalize(NORMAL + (mat3(VIEW_MATRIX) * (rise * bevel + flute * 0.68) * bare - slope) * detail);
// Low raking light picks out the leading edges even inside the canyon.
float raking = dot(NORMAL, mat3(VIEW_MATRIX) * vec3(-0.741, 0.31, -0.596));
EMISSION += vec3(0.32, 0.197, 0.093) * pow(max(raking, 0.0), 4.0) * bare * detail * (1.0 - cuts);
NORMAL_MAP = vec3(0.5, 0.5, 1.0);
NORMAL_MAP_DEPTH = 0.0;
