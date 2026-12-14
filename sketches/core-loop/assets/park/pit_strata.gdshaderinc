// The cinder road gives way to ironstone along the cut. Beds dip through the
// entire bowl, even where the bank turns away from the projected rock texture.
vec3 face = normalize(w_normal);
float bank = 1.0 - smoothstep(0.52, 0.91, face.y);
vec2 shelf = v_vertex.xz + vec2(0.31, -0.24) * v_vertex.y;
float fold = texture(noise_texture, shelf * 0.005).r;
vec3 talus = texture(noise_texture, shelf.yx * 0.028 + vec2(fold, 0.5) * 0.17).rgb;
vec3 dip = vec3(-0.092, 1.0, 0.075);
float bed = dot(v_vertex, dip) + 5.7 * fold + 1.23 * talus.r + 0.22 * talus.g;
float span = dot(v_vertex.xz, vec2(0.74, 0.67));
vec3 flakes = texture(noise_texture, vec2(span * 0.049, bed * 0.084) + 0.08 * talus.rg).rgb;
float oxide = texture(noise_texture, vec2(span * 0.003, bed * 0.033)).r;
float layer = bed * 0.233 + 0.21 * sin(bed * 0.66) + 0.28 * flakes.r;
float width = fwidth(layer);
float cleft = (1.0 - smoothstep(0.01, 0.066 + width, abs(fract(layer + 0.5) - 0.5)))
		* (1.0 - smoothstep(0.05, 0.32, width));
float lip = smoothstep(0.53, 0.97, cos((layer - 0.12) * TAU));
vec3 seam = mix(vec3(0.095, 0.065, 0.088), vec3(0.58, 0.198, 0.087), smoothstep(0.28, 0.67, oxide));
seam = mix(seam, vec3(0.78, 0.43, 0.21), lip * smoothstep(0.34, 0.76, talus.r) * 0.61);
seam *= max(0.16, 0.94 + 1.18 * (flakes.g - 0.5) + 0.6 * (talus.g - 0.5) - 0.62 * cleft);
ALBEDO = mix(ALBEDO, seam * sqrt(color_map.rgb) * macrov, bank * 0.95);
// The dark side of each bench catches the warm bounce off the opposite wall.
EMISSION = seam * bank * vec3(0.081, 0.071, 0.063);
NORMAL_MAP_DEPTH *= 1.0 - 0.91 * bank;
vec3 rise = dip - face * dot(dip, face);
float bevel = 0.22 * sin(layer * TAU) + 0.57 * (flakes.g - 0.5);
NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * rise * bevel * bank);
