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
	float burnt = 1.0 - smoothstep(4.5, 9.5, radius + (grit.g - 0.5) * 3.2);
	float oxides = 1.0 - smoothstep(0.45, 2.0, abs(radius - 8.2 + grit.r * 0.83));
	float scrape = abs(abs(radius + 0.32 * grit.r - 19.0) - 0.82);
	float grooved = (1.0 - smoothstep(0.08, 0.48, scrape)) * smoothstep(-5.0, 6.0, -lee.x + lee.y * 0.6 + grit.g * 8.0);
	float dust_lip = (1.0 - smoothstep(0.14, 0.46, abs(scrape - 0.47))) * grooved;
	// Weathered granite dust, faint soot patches around the anchor rings, and shallow gravel scuffs.
	vec3 stone = mix(ALBEDO, grit_color, 0.52 * sand + 0.08 * lip);
	stone = mix(stone, vec3(0.22, 0.21, 0.20) * (0.78 + 0.35 * grit.b), 0.42 * burnt);
	stone = mix(stone, vec3(0.46, 0.36, 0.28), 0.28 * oxides);
	stone = mix(stone, vec3(0.30, 0.27, 0.24), grooved * 0.36) + vec3(0.10, 0.09, 0.07) * dust_lip;
	ALBEDO = mix(ALBEDO, stone, reach);
	ROUGHNESS = mix(ROUGHNESS, 0.90, max(burnt, grooved) * reach);
}
