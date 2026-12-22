// Flume canyon slickrock: banded red and cream sandstone, recessed foot undercuts,
// vertical joint ribs and desert varnish, talus darkening, and zero cyan seam on steep corners.
vec3 p = v_vertex;
vec3 face = normalize(w_normal);
float bank = 1.0 - smoothstep(0.62, 0.95, face.y);
float steep = 1.0 - smoothstep(0.28, 0.72, face.y);
float detail = 1.0 - smoothstep(55.0, 280.0, v_vertex_xz_dist);
vec2 shelf = p.xz + vec2(0.29, -0.22) * p.y;
float fold = texture(noise_texture, shelf * 0.0051).r;
float eddy = texture(noise_texture, shelf.yx * 0.017 + 0.63).r;
float macro_buttress = texture(noise_texture, p.xz * 0.009 + vec2(0.17, -0.31)).r;
vec3 floor_tile = texture(noise_texture, shelf * 0.084 + vec2(eddy, fold) * 0.43).rgb;
vec2 crosswind = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * shelf;
vec3 gravel = texture(noise_texture, crosswind * 0.174 + 0.082 * floor_tile.r).rgb;

// Slanted sedimentary beds sweep wide on the flats and pinch into crisp ledges on canyon walls.
vec3 dip = vec3(0.115, 1.0, -0.068);
float bed = dot(p, dip) + 2.85 * fold + 1.35 * eddy + 0.95 * (macro_buttress - 0.5)
		+ 0.25 * floor_tile.r + 0.055 * gravel.r;
vec2 rock_scale = vec2(0.068, 0.118);
vec2 offset = vec2(0.045 * eddy, 0.029 * floor_tile.r);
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
float layer = bed * 0.34 + 0.18 * sin(bed * 0.79 + fold * 3.1) + 0.12 * chip;
float width = fwidth(layer);
float edge = abs(fract(layer + 0.5) - 0.5);
float cleft = (1.0 - smoothstep(0.011, 0.048 + width, edge))
		* (1.0 - smoothstep(0.04, 0.26, width));
float ledge = smoothstep(0.52, 0.92, cos((layer - 0.08) * TAU));

// Vertical sandstone joint fissures & buttress pilaster breakup along long canyon walls.
float wall_u = mix(p.x, p.z, axis_blend);
float col_noise = texture(noise_texture, vec2(wall_u * 0.019, p.y * 0.004 + 0.37)).g;
float col_fine = texture(noise_texture, vec2(wall_u * 0.061 + fold * 0.25, p.y * 0.011)).r;
float fissure = 0.0;
float rib = smoothstep(0.32, 0.78, col_noise * 0.65 + macro_buttress * 0.35) * bank;

// Richer alternating terracotta oxide and warm cream limestone strata.
float mineral = 0.5 + 0.5 * sin(bed * 0.58 + fold * 4.9 + 0.62 * sin(bed * 1.13));
float cream_band = smoothstep(0.58, 0.74, mineral + chip * 0.11) * (1.0 - smoothstep(0.81, 0.94, mineral));
float dark_band = smoothstep(0.55, 0.85, 1.0 - mineral) * bank;
float varnish = smoothstep(0.46, 0.82, 0.62 * bank_tile.r + 0.38 * eddy) * bank;
float upper_cap = smoothstep(0.62, 0.94, bank_tile.g * 0.35 + smoothstep(32.0, 44.0, p.y) * 0.65) * bank;
vec3 oxide = mix(vec3(0.245, 0.068, 0.042), vec3(0.64, 0.225, 0.108), mineral);
vec3 rock = mix(oxide, vec3(0.95, 0.745, 0.52), cream_band * (0.45 + 0.52 * fold));
rock = mix(rock, vec3(0.91, 0.76, 0.58), upper_cap * 0.26);
rock = mix(rock, vec3(0.14, 0.052, 0.036), dark_band * 0.32);
rock = mix(rock, vec3(0.105, 0.058, 0.062), varnish * 0.34);
rock *= max(0.14, 0.84 + 0.25 * ledge + 0.10 * rib - 0.56 * cleft + 1.38 * (chip - 0.47));

// Recessed foot undercut and darker, damper lower sandstone (keeps the wooden trough brightest).
float foot_h = clamp((p.y + 6.0) / 14.0, 0.0, 1.0);
float undercut = (1.0 - smoothstep(0.05, 0.55, foot_h + (eddy - 0.5) * 0.28)) * bank;
float lower_damp = (1.0 - smoothstep(0.0, 0.92, clamp((p.y + 4.0) / 16.0, 0.0, 1.0))) * bank;
rock *= mix(1.0, 0.46, undercut * 0.72);
rock *= mix(vec3(1.0), vec3(0.66, 0.60, 0.56), lower_damp * 0.65);

// Windblown sand settles on the canyon floor; bedrock fans push out at cliff feet.
float sand_depth = 0.14 * fold + 0.23 * eddy + 0.28 * floor_tile.r + 0.16 * gravel.r + 0.19 * (1.0 - mineral);
float dust = smoothstep(0.34, 0.65, sand_depth);
vec3 sand = mix(vec3(0.49, 0.24, 0.115), vec3(0.84, 0.61, 0.39), dust);
float drift = smoothstep(0.29, 0.69, 0.64 * eddy + 0.36 * floor_tile.r);
vec3 silt = texture(noise_texture, crosswind.yx * vec2(0.18, 0.27) + 0.09 * floor_tile.r).rgb;
float grain = mix(gravel.b, floor_tile.b, drift);
float chips = smoothstep(0.47, 0.63, 0.68 * silt.g + 0.32 * gravel.r);
sand *= max(0.24, 1.0 + (grain - 0.5) * mix(0.52, 1.85, drift) + detail * (silt.b - 0.50) * 1.24);
float fan = smoothstep(0.32, 0.76, v_scarp + 0.63 * (floor_tile.r - 0.5) + 0.32 * (gravel.r - 0.5));
float bare = max(max(bank, fan), 0.90 * (1.0 - smoothstep(0.384, 0.572, sand_depth)));
rock *= 1.0 + fan * (0.76 * (floor_tile.g - 0.5) - 0.14);

vec2 joints = vec2(0.049 * shelf.x - 0.032 * shelf.y, 0.028 * shelf.x + 0.036 * shelf.y);
float plate = texture(noise_texture, joints + vec2(fold, eddy) * 0.34 + floor_tile.r * 0.034).g;
float flakes = mix(plate, chip, 0.13 + 0.48 * bank) + 0.10 * (gravel.g - 0.46);
float aa = min(0.13, fwidth(flakes));
float cuts = (1.0 - smoothstep(0.209, 0.33 + aa, flakes)) * detail;
float rim = (1.0 - smoothstep(0.014, 0.047 + aa, abs(flakes - 0.357))) * detail;
rock *= max(0.28, 1.0 - 0.68 * cuts + 0.21 * rim + (gravel.g - 0.47) * 0.68);
rock += vec3(0.31, 0.20, 0.115) * rim * smoothstep(0.34, 0.64, eddy + 0.17 * silt.b);
vec3 stone = mix(sand, rock, bare);
stone = mix(stone, rock * (0.35 + 1.18 * silt.r), chips * detail * (0.58 + 0.32 * fan));
float quartz = smoothstep(0.55, 0.72, 0.46 * silt.b + 0.54 * gravel.g);
stone += vec3(0.26, 0.16, 0.09) * quartz * detail * (0.45 + chips);

// Darken scree fans at the foot of walls; subtle moisture seep in low wash pockets.
float mark = p.y + 1.61 * (floor_tile.r - 0.48) + 0.49 * (silt.g - 0.45);
float seep = (1.0 - smoothstep(-1.7, 1.34, mark)) * v_scarp;
stone *= mix(vec3(1.0), vec3(0.46, 0.52, 0.56), seep * 0.78);
stone *= mix(1.0, 0.76, fan * (1.0 - bank) * 0.55);
stone += vec3(0.24, 0.17, 0.072) * v_scarp * chips * (1.0 - smoothstep(0.08, 0.47, abs(mark - 0.54)));

vec3 distant = mix(vec3(0.56, 0.29, 0.16), vec3(0.36, 0.135, 0.085), bank);
// Neutralize any baked teal/verdigris vertex tint on canyon corner slopes into warm sandstone
// (removes the sharp vertical cyan seam seen on steep buttress edges).
float teal_bite = clamp((max(color_map.g, color_map.b) - color_map.r) * 2.4, 0.0, 1.0);
vec3 base_tint = mix(color_map.rgb, sqrt(color_map.rgb), bank * 0.52);
vec3 warm_cliff = mix(vec3(0.95, 0.80, 0.66), vec3(0.74, 0.54, 0.40), bank * 0.4);
vec3 tint = mix(base_tint, warm_cliff, teal_bite * 0.96);

ALBEDO = mix(distant, stone, 0.52 + 0.48 * detail) * tint * mix(vec3(1.0), macrov, 0.58);
float sunward = smoothstep(0.0, 0.91, dot(face, vec3(-0.54, 0.66, -0.52)));
EMISSION = stone * vec3(0.26, 0.175, 0.09) * sunward * (0.50 + 0.42 * bare) * (1.0 - undercut * 0.7);
ROUGHNESS = mix(0.89, 0.72 + 0.16 * chip, bare) - 0.26 * seep;
SPECULAR = 0.26;
AO = 1.0 - clamp(0.42 * cleft + 0.30 * cuts + 0.38 * fissure + 0.44 * undercut, 0.0, 0.88) * bare;
AO_LIGHT_AFFECT = 0.48;

// Relief normal across horizontal bedding shelves + vertical buttress ribs.
vec3 rise = dip - face * dot(dip, face);
float bevel = sin((layer - 0.04) * TAU) * (0.11 + 0.25 * ledge);
vec3 flute = cross(face, vec3(0.0, 1.0, 0.0)) * ((bank_tile.r - 0.5) + (col_noise - 0.5) * 0.95);
float relief = 0.025 * grain + 0.029 * silt.b + 0.064 * gravel.g
		+ bare * (0.132 * chip + 0.095 * plate - 0.078 * cuts - 0.092 * cleft - 0.11 * fissure + 0.022 * rim);
vec3 dx_m = dFdx(VERTEX);
vec3 dy_m = dFdy(VERTEX);
vec3 right = cross(dy_m, NORMAL);
vec3 forward = cross(NORMAL, dx_m);
float area = dot(dx_m, right);
vec3 slope = (right * dFdx(relief) + forward * dFdy(relief)) * (sign(area) / max(abs(area), 0.00001));
slope *= inversesqrt(1.0 + dot(slope, slope) * 2.55);
NORMAL = normalize(NORMAL + (mat3(VIEW_MATRIX) * (rise * bevel + flute * 0.82) * bare - slope) * detail);
float raking = dot(NORMAL, mat3(VIEW_MATRIX) * vec3(-0.741, 0.31, -0.596));
EMISSION += vec3(0.32, 0.20, 0.096) * pow(max(raking, 0.0), 3.6) * bare * detail * (1.0 - cuts) * (1.0 - fissure * 0.7);
NORMAL_MAP = vec3(0.5, 0.5, 1.0);
NORMAL_MAP_DEPTH = 0.0;
