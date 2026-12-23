// For the ground of a park with stepped walls. Far off the mesh has a corner every 4 to 32 m, so it hangs like an
// apron from the last corner on a wall to the first one before it. It is left out where it hides rock, and stays
// where a look past it comes down on open ground, which would be a hole.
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
		vec3 look = v_vertex - CAMERA_POSITION_WORLD;
		if (IN_SHADOW_PASS || look.y > -0.001) { discard; }
		ivec3 landing = get_index_coord(floor(UV + look.xz * _vertex_density * over / -look.y), FRAGMENT_PASS);
		if (landing.z < 0 || texelFetch(_height_maps, landing, 0).r > solid + 1.0) { discard; }
	}
}
#endif
