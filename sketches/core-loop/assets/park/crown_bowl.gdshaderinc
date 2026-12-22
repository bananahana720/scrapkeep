// Bearings are in metres from the spire. The scars are in the stone,
// underneath the ring, warning marks and the runner's narrow burnt line.
vec2 bowl = v_vertex.xz - vec2(0.0, 470.0);
float range_m = length(bowl);
if (range_m < 132.0) {
	vec2 wind = vec2(0.94, 0.342);
	vec2 across = vec2(-wind.y, wind.x);
	vec2 drift = vec2(dot(bowl, wind), dot(bowl, across));
	vec3 grit = texture(noise_texture, bowl * 0.074).rgb;
	float ripple = texture(noise_texture, drift * vec2(0.007, 0.128) + 0.13 * grit.r).g;
	float chip = texture(noise_texture, bowl * 0.38).b;
	float reach = 1.0 - smoothstep(105.0, 132.0, range_m);
	float lip = smoothstep(0.28, 0.82, ripple + 0.13 * chip);
	vec3 grit_color = vec3(0.78, 0.46, 0.207) * (0.58 + 0.55 * grit.b + 0.39 * lip);
	// Pick the nearest mooring. Each post has two partial, parallel arcs
	// scraped out by its tether, and a long, striped tail in its lee.
	vec2 arm = bowl - vec2(bowl.x < 0.0 ? -39.0 : 39.0, -22.5);
	vec2 north = bowl - vec2(0.0, 45.0);
	if (dot(north, north) < dot(arm, arm)) { arm = north; }
	vec2 lee = vec2(dot(arm, wind), dot(arm, across));
	float sand = smoothstep(1.0, 9.0, lee.x) * (1.0 - smoothstep(25.0, 71.0, lee.x));
	sand *= 1.0 - smoothstep(2.0, 10.0 + 8.0 * ripple, abs(lee.y + 2.0 * grit.r));
	float radius = length(arm);
	float burnt = 1.0 - smoothstep(5.7, 11.5, radius + (grit.g - 0.5) * 3.6);
	float oxides = 1.0 - smoothstep(0.35, 1.6, abs(radius - 8.2 + grit.r * 0.83));
	float scrape = abs(abs(radius + 0.32 * grit.r - 19.0) - 0.82);
	float grooved = (1.0 - smoothstep(0.06, 0.44, scrape)) * smoothstep(-5.0, 6.0, -lee.x + lee.y * 0.6 + grit.g * 8.0);
	float chipped = (1.0 - smoothstep(0.14, 0.42, abs(scrape - 0.47))) * grooved;
	// Bolts fuse the sandstone into branching, blue-green glass. Break
	// the veins with a second, much finer fracture scale.
	float cracks = abs(grit.r + 0.055 * (chip - 0.5) - 0.51);
	float branches = abs(grit.g + 0.14 * grit.r - 0.61);
	float vein = min(cracks, branches + 0.075 * grit.b);
	float strike = max(1.0 - smoothstep(7.0, 27.0, range_m), 1.0 - smoothstep(6.0, 18.0, radius));
	float glass = (1.0 - smoothstep(0.006, 0.052, vein)) * strike;
	float edge_glint = (1.0 - smoothstep(0.002, 0.014, abs(vein - 0.018))) * strike;
	vec3 stone = mix(ALBEDO, grit_color, 0.84 * sand + 0.11 * lip);
	stone = mix(stone, vec3(0.046, 0.032, 0.042) * (0.55 + grit.b), 0.92 * burnt);
	stone = mix(stone, vec3(0.485, 0.145, 0.036), 0.64 * oxides);
	stone = mix(stone, vec3(0.029, 0.016, 0.013), grooved * 0.91) + vec3(0.59, 0.33, 0.14) * chipped;
	stone = mix(stone, vec3(0.018, 0.097, 0.121), glass) + vec3(0.13, 0.41, 0.43) * edge_glint;
	ALBEDO = mix(ALBEDO, stone, reach);
	ROUGHNESS = mix(ROUGHNESS, 0.095, glass);
	METALLIC = mix(METALLIC, 0.38, glass);
}
