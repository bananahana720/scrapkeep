// The ground says which side is which before anything on it does: white salt to the west, scorched clay to the east,
// a cold ring of ash between. Bearings are from the middle of the yard.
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
ROUGHNESS = mix(ROUGHNESS, 0.97, max(groove, salt * 0.6));
