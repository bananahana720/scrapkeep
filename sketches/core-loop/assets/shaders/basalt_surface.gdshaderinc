// Column joints follow the cooling front. On neighbouring faces of a shaft
// the short transverse breaks fall at different heights.
Surface basalt_rock(vec3 p, vec3 n, float cover, float wet, vec3 shore) {
	vec3 facet = world_facet(p, n);
	vec3 w = max(pow(abs(facet), vec3(6.0)) - 0.002, vec3(0.0));
	w /= dot(w, vec3(1.0));
	vec2 flow = vec2(p.x + p.z, p.y + dot(p.xz, vec2(0.062, -0.081)));
	float fold = world_patch(flow * vec2(0.046, 0.113)) - 0.5;
	float scale = world_patch(flow * vec2(0.23, 0.42)) - 0.5;
	vec3 q = vec3(p.x, -flow.y + 1.48 * fold + 0.27 * scale, p.z);
	vec3 dx = dFdx(q);
	vec3 dy = dFdy(q);
	float pixel = max(length(dx), length(dy));
	float family = world_patch(p.xz / 24.0 + p.y * 0.012);
	float wall = 1.0 - smoothstep(0.47, 0.82, abs(facet.y));
	float upright = smoothstep(0.31, 0.66, family + fold * 0.28) * wall;
	vec3 stretch = vec3(1.0, 1.57, 1.0);
	WorldScan lava = world_stone(world_beds.y, q * stretch, dx * stretch, dy * stretch, w, 6.6, fold + 0.5);
	WorldScan block = world_stone(world_beds.z, q, dx, dy, w, 4.7, scale + 0.5);
	lava.ah.rgb *= vec3(1.54, 1.74, 2.10);
	block.ah.rgb *= vec3(2.93, 3.77, 4.88);
	WorldScan stone = world_blend(lava, block, upright + 0.36 * scale);
	// A long, uneven lip of oxidised lava runs across the smoother tube walls.
	float wash = world_patch(vec2(flow.x * 0.08, -q.y * 1.1));
	float iron = smoothstep(0.42, 0.86, wash + 0.31 * scale) * (1.0 - upright) * smoothstep(-0.25, 0.25, facet.y);
	stone.ah.rgb *= mix(vec3(0.94, 0.97, 1.04), vec3(1.72, 1.27, 0.88), iron);
	if (wall > 0.0) {
		bool across = abs(facet.x) > abs(facet.z);
		float run = across ? p.z : p.x;
		// Cooling fronts fan out as they rise. Shorter breaks knock
		// chunks out of a shaft without bending it into a corrugation.
		float fan = world_patch(vec2(run / 19.0, p.y / 24.0)) - 0.5;
		float x = run + 3.45 * fan + 0.036 * p.y;
		// A run of columns fails as a unit. Broken crowns and deep
		// recesses read from the opposite wall after the joints disappear.
		float shear = world_patch(vec2(run * 0.11, p.y * 0.068));
		float group = (x + 2.7 * fold + 0.65 * scale + 2.1 * shear + 6.4 * world_patch(vec2(x / 15.0, 0.0))) / 13.8;
		float shaft = floor(group);
		float mass = world_grain(vec2(shaft, 13.7));
		float crown = p.y + 3.6 * scale + 9.1 * fold + 4.6 * shear + 1.32 * (stone.ah.a - 0.5);
		float ledge = (crown + 24.0 * mass) / (12.0 + 21.0 * mass);
		float relief = world_grain(vec2(shaft, floor(ledge)));
		float bay = smoothstep(0.6, 0.87, relief + 0.27 * (shear - 0.5));
		float height = mix(0.5, 3.0, mass) * (1.0 - 0.82 * bay);
		float side = fract(group) - 0.5;
		float lip = (0.5 - abs(side)) * 13.8;
		float turn = (1.0 - smoothstep(0.11, height + pixel, lip)) * (0.12 + 0.81 * relief);
		float top = 1.0 - smoothstep(0.0, 0.061, fract(-ledge));
		vec3 axis = across ? WORLD_Z : WORLD_X;
		stone.slope += wall * (axis * sign(side) * turn * 0.89 + WORLD_Y * top * 0.9);
		stone.ah.rgb *= mix(1.0, (0.79 + 0.18 * height + 0.28 * top) * (1.0 - 0.40 * bay - 0.30 * turn), wall);
		float col = (x + 0.47 * fold + 0.13 * scale + 1.16 * world_patch(vec2(x / 3.8, 0.0))) / world_column_m;
		float key = world_grain(vec2(floor(col), 0.27));
		float edge = fract(col) - 0.5;
		float ridge = 0.43 * (world_grain(vec2(floor(col), 2.6)) - 0.5);
		float joint = (0.5 - abs(edge)) * world_column_m;
		float split = (p.y + 0.22 * scale) / (2.4 + key * 4.7) + key;
		float end = abs(fract(split + 0.5) - 0.5) * (2.4 + key * 4.7);
		float shade = 1.0 - smoothstep(0.014, 0.083 + pixel, min(joint, end));
		float weight = upright * (1.0 - smoothstep(0.025, 0.095, pixel));
		float bevel = smoothstep(ridge - 0.065, ridge + 0.065, edge) - 0.5;
		bevel *= 0.32 + 0.65 * key;
		stone.slope += axis * bevel * weight;
		stone.ah.rgb *= 1.0 + weight * (0.62 * (key - 0.5) - 0.67 * shade);
	}
	stone.ah.rgb *= 1.0 + 0.34 * cover * smoothstep(0.52, 0.95, facet.y);
	return world_finish(stone, shore, n, pixel, wet);
}

Surface basalt_ground(vec3 p, vec3 n, vec4 masks, vec4 field, float wet) {
	vec2 dx = dFdx(p.xz);
	vec2 dy = dFdy(p.xz);
	float pixel = max(length(dx), length(dy));
	float pool = world_patch(p.xz / 11.3);
	float grain = world_patch(p.xz * 0.69);
	float foot = 1.0 - smoothstep(0.0, 5.2 + 11.0 * pool, field.g);
	float trail = masks.r;
	float gravel = max(foot, masks.g) * (0.68 + 0.41 * grain) * (1.0 - 0.6 * trail);
	WorldScan ash = world_scatter(world_floor_layers.x, p.xz, dx, dy, 2.3);
	ash.ah.rgb *= vec3(1.39, 1.69, 2.23);
	WorldScan plate = world_scatter(world_floor_layers.w, p.xz, dx, dy, 4.4);
	plate.ah.rgb *= vec3(2.24, 2.89, 3.95);
	float exposure = 0.91 * pool + masks.b * 0.53 + grain * 0.19 - 0.52 * trail;
	WorldScan floor_scan = world_blend(ash, plate, exposure);
	if (gravel > 0.0) {
		WorldScan chips = world_scatter(world_floor_layers.z, p.xz, dx, dy, 2.75);
		chips.ah.rgb *= vec3(0.62, 0.65, 0.82);
		floor_scan = world_blend(floor_scan, chips, gravel + 0.38 * (chips.ah.a - floor_scan.ah.a));
	}
	float worn = 1.0 - smoothstep(0.14, 0.44 + pixel, abs(field.r - 1.52 + grain * 0.13));
	floor_scan.ah.rgb *= (0.78 + pool * 0.42) * (1.0 + trail * (0.56 + 0.35 * worn));
	float damp = smoothstep(0.37, 0.87, pool + grain * 0.31 - 0.13 * floor_scan.ah.a);
	damp *= (1.0 - smoothstep(0.07, 0.46, field.b)) * (1.0 - 0.64 * trail);
	// Viscous skin piles into rope-like folds as the faster centre
	// runs past the shoulders. Keep cinders outside the ragged margin.
	float heat = textureLod(world_lava, (p.xz * 0.5 + 400.5) / 801.0, 0.0).r;
	float width = 3.65 + 3.1 * pool + 1.6 * grain;
	float grit = world_patch(p.xz * 2.61);
	float crust = smoothstep(-1.2, 1.4, width + 8.0 * (heat - 1.0) + 1.16 * (plate.ah.a + grit - 1.0));
	if (crust > 0.0) {
		vec2 axis = vec2(0.59, 0.81);
		float ridge = dot(axis, p.xz) + 3.7 * pool + 0.67 * grain + 1.32 * world_patch(p.xz * 0.26) + 0.079 * grit + 0.046 * (plate.ah.a - 0.5);
		float angle = ridge * 15.6 + 1.52 * sin(ridge * 4.1);
		float ribs = 1.0 - smoothstep(0.04, 0.22, pixel);
		float crest = pow(0.5 + 0.5 * cos(angle), 3.0) * ribs;
		plate.ah.rgb *= vec3(0.18, 0.24, 0.32) * (0.79 + 0.94 * crest);
		plate.slope += vec3(axis.x, 0.0, axis.y) * sin(angle) * (0.16 * ribs + 0.71 * crest);
		plate.roughness = mix(0.58, 0.36, crest);
		floor_scan = world_blend(floor_scan, plate, crust);
		damp *= 1.0 - crust;
	}
	return world_finish(floor_scan, p, n, pixel, max(wet, damp * 0.75));
}

// Cold rafts of crust split above the flowing core. Glow sits strictly inside thin
// cracks of dark black crust: brightest in the fresh break, dull red nearby, black after.
vec3 basalt_lava(vec2 p, float pixel, inout vec3 albedo, inout float roughness) {
	vec2 uv = (p * 0.5 + 400.5) / 801.0;
	float heat = textureLod(world_lava, uv, 0.0).r;
	if (heat <= 0.0) { return vec3(0.0); }
	vec2 warp = vec2(world_patch(p * 0.19), world_patch(p * 0.14 + 1.8)) - 0.5;
	vec2 q = p + warp * 3.2 + (world_patch(p * 0.71) - 0.5) * 0.65;
	float distance_m = (1.0 - textureLod(world_lava, (q * 0.5 + 400.5) / 801.0, 0.0).r) * 8.0;
	float crust = world_patch(q * 0.68) + 0.34 * world_patch(q * 2.4) + 0.14 * (world_patch(p * 5.8) - 0.5) * (1.0 - smoothstep(0.03, 0.12, pixel));
	float chip = (world_patch(p * 3.64) - 0.5) * (1.0 - smoothstep(0.04, 0.2, pixel));
	// Narrow crisp crack network across dark crusted channel floor (zero wide soft orange ribbons).
	float lip = abs(distance_m + 0.72 * crust + chip * 0.10 - 1.55);
	float rim_hot = (1.0 - smoothstep(0.008, 0.042 + pixel * 0.55, lip)) * (1.0 - smoothstep(0.14, 0.45, pixel));
	float rim_red = (1.0 - smoothstep(0.035, 0.14 + pixel, lip)) * (1.0 - smoothstep(0.18, 0.55, pixel));
	float split = abs(world_patch(q * 0.42) + 0.15 * crust + 0.025 * chip - 0.54);
	float split2 = abs(world_patch(q * 0.85 + vec2(3.1, -2.4)) + 0.11 * crust - 0.52);
	float crack_hot = max(
		(1.0 - smoothstep(0.003, 0.011 + 0.08 * pixel, split)),
		(1.0 - smoothstep(0.002, 0.008 + 0.07 * pixel, split2)) * 0.85
	) * (1.0 - smoothstep(0.08, 0.28, pixel));
	float crack_red = max(
		(1.0 - smoothstep(0.008, 0.036 + 0.12 * pixel, split)),
		(1.0 - smoothstep(0.006, 0.024 + 0.10 * pixel, split2)) * 0.75
	) * (1.0 - smoothstep(0.10, 0.34, pixel));
	float edge = 1.0 - smoothstep(1.2, 4.6, distance_m);
	float gate = smoothstep(0.04, 0.42, heat) * edge;
	// Dark cooled basalt crust surrounds every glowing crack (like pahoehoe-lava-01.jpg).
	float crust_dark = smoothstep(0.1, 0.85, edge) * (0.65 + 0.35 * smoothstep(0.25, 0.75, crust));
	albedo *= mix(1.0, 0.18, crust_dark);
	roughness = mix(roughness, 0.46, crust_dark * 0.75);
	float hot = max(rim_hot, crack_hot) * gate;
	float dull = max(rim_red, crack_red) * gate * (1.0 - hot);
	// Bright yellow-orange in fresh narrow break, dull deep red nearby, black cooled crust past ~1 m.
	vec3 col_red = vec3(0.42, 0.028, 0.002);
	vec3 col_hot = vec3(1.85, 0.46, 0.055);
	return col_red * dull + col_hot * hot;
}
