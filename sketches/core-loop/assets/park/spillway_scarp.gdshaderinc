// A high neighbour exposes the rock apron before the slope itself. Read the
// terrain at each nearby vertex, including across the clipmap's region seams.
v_scarp = 0.0;
if (v_vertex_xz_dist < 190.0 && v_region.z >= 0 && !hole) {
	vec2 north = vec2(0.0, 9.0) * _vertex_density;
	vec2 east = north.yx;
	float a = texelFetch(_height_maps, get_index_coord(UV + north, VERTEX_PASS), 0).r;
	float b = texelFetch(_height_maps, get_index_coord(UV - north, VERTEX_PASS), 0).r;
	float c = texelFetch(_height_maps, get_index_coord(UV + east, VERTEX_PASS), 0).r;
	float d = texelFetch(_height_maps, get_index_coord(UV - east, VERTEX_PASS), 0).r;
	float rise = max(max(a, b), max(c, d)) - v_vertex.y;
	v_scarp = smoothstep(2.5, 11.0, rise) * (1.0 - smoothstep(120.0, 185.0, v_vertex_xz_dist));
}
