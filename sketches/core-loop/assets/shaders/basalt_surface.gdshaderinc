// Column joints follow the cooling front. On neighbouring faces of a shaft
// the short transverse breaks fall at different heights.
Surface basalt_rock(vec3 p, vec3 n, float cover, float wet) {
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
	float upright = smoothstep(0.31, 0.66, family + fold * 0.28) * (1.0 - smoothstep(0.47, 0.82, abs(facet.y)));
	vec3 stretch = vec3(1.0, 1.57, 1.0);
	WorldScan lava = world_stone(world_beds.y, q * stretch, dx * stretch, dy * stretch, w, 6.6, fold + 0.5);
	WorldScan block = world_stone(world_beds.z, q, dx, dy, w, 4.7, scale + 0.5);
	lava.ah.rgb *= vec3(1.54, 1.74, 2.10);
	block.ah.rgb *= vec3(2.93, 3.77, 4.88);
	WorldScan stone = world_blend(lava, block, upright + 0.36 * scale);
	// A long, uneven lip of oxidised lava runs across the smoother tube walls.
	float wash = world_patch(vec2(flow.x * 0.08, -q.y * 1.1));
	float iron = smoothstep(0.38, 0.83, wash + 0.31 * scale) * (1.0 - upright);
	stone.ah.rgb *= mix(vec3(0.94, 0.97, 1.04), vec3(1.72, 1.27, 0.88), iron);
	if (upright > 0.0) {
		bool across = abs(facet.x) > abs(facet.z);
		float x = (across ? p.z : p.x) + 0.053 * p.y;
		float col = (x + 0.23 * fold + 0.059 * scale + 0.46 * world_patch(vec2(x / 3.8, 0.0))) / world_column_m;
		float key = world_grain(vec2(floor(col), 0.27));
		float edge = fract(col) - 0.5;
		float joint = (0.5 - abs(edge)) * world_column_m;
		float split = (p.y + 0.22 * scale) / (2.4 + key * 4.7) + key;
		float end = abs(fract(split + 0.5) - 0.5) * (2.4 + key * 4.7);
		float shade = 1.0 - smoothstep(0.014, 0.083 + pixel, min(joint, end));
		float weight = upright * (1.0 - smoothstep(0.08, 0.38, pixel));
		stone.slope += (across ? WORLD_Z : WORLD_X) * 0.48 * sign(edge) * weight;
		stone.ah.rgb *= 1.0 + weight * (0.44 * (key - 0.5) - 0.71 * shade);
	}
	stone.ah.rgb *= 1.0 + 0.34 * cover * smoothstep(0.52, 0.95, facet.y);
	return world_finish(stone, p, n, pixel, wet);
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
	return world_finish(floor_scan, p, n, pixel, max(wet, damp * 0.75));
}
