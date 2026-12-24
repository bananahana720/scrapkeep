// For the ground of a park with stepped walls. Far off the mesh has a corner every 4 to 32 m, so it hangs like an
// apron from the last corner on a wall to the first one before it. It is left out where a look past it meets the rock
// cliff_skin.gd draws, and stays where the look meets ground, also the gravel at a wall's foot: nothing else is there.
// The sliding tailings wear the same rock on a mesh of their own, which has none of the names the terrain has.
#ifdef FRAGMENT_PASS
if (v_vertex_xz_dist > 150.0 && textureLod(cliff_mask, on_mask, 4.0).r > 0.0) {
	vec2 cell = floor(UV);
	vec2 part = fract(UV);
	vec4 corner = vec4(texelFetch(_height_maps, get_index_coord(cell, FRAGMENT_PASS), 0).r,
			texelFetch(_height_maps, get_index_coord(cell + vec2(1.0, 0.0), FRAGMENT_PASS), 0).r,
			texelFetch(_height_maps, get_index_coord(cell + vec2(0.0, 1.0), FRAGMENT_PASS), 0).r,
			texelFetch(_height_maps, get_index_coord(cell + vec2(1.0), FRAGMENT_PASS), 0).r);
	vec2 across = mix(corner.xz, corner.yw, part.x);
	float solid = mix(across.x, across.y, part.y);
	// On a wall itself its foot counts.
	float foot = min(min(corner.x, corner.y), min(corner.z, corner.w));
	if (max(max(corner.x, corner.y), max(corner.z, corner.w)) - foot > 2.5) { solid = foot; }
	float over = v_vertex.y - solid;
	if (over > 1.0) {
		if (IN_SHADOW_PASS) { discard; }
		// Follow the look to the true ground, in long steps and then in halves. It goes no farther than an apron can
		// hang before its wall: a look that is almost level would otherwise step right over the edge of a bench.
		vec3 look = v_vertex - CAMERA_POSITION_WORLD;
		float run = length(look.xz);
		float reach = look.y < -0.001 ? min(over / -look.y * run + 4.0, 72.0) : 72.0;
		vec3 way = look * (reach / run);
		float clear_to = 0.0;
		float hit = 1.0;
		bool met = false;
		for (int i = 1; i <= 16; i++) {
			float t = i <= 12 ? float(i) / 12.0 : 0.5 * (clear_to + hit);
			ivec3 there = get_index_coord(floor(UV + 0.5 + way.xz * _vertex_density * t), FRAGMENT_PASS);
			if (there.z < 0) { discard; }
			if (texelFetch(_height_maps, there, 0).r >= v_vertex.y + way.y * t) {
				hit = t;
				met = true;
				i = max(i, 12);
			} else {
				clear_to = t;
			}
		}
		if (!met || textureLod(cliff_mask, on_mask + way.xz * hit / 1602.0, 0.0).r * 255.0 > 220.0) { discard; }
	}
}
#endif
