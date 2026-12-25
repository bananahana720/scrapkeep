// Soft patches about one unit wide, from 0 to 1, for breaking up an edge or a colour.
#ifndef WORLD_PATCH
#define WORLD_PATCH

float world_grain(vec2 cell) {
	vec3 v = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

// Two cells that share a corner must feed the hash the same number. Written as
// cell + 1.0 the compiler reuses the first corner's product and rounds it
// differently, and one cell in 200 ends in a ruler-straight step.
vec2 world_next(vec2 cell, vec2 corner) {
	return floor(cell + corner + 0.5);
}

float world_patch(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(world_grain(cell), world_grain(world_next(cell, vec2(1.0, 0.0))), f.x),
			mix(world_grain(world_next(cell, vec2(0.0, 1.0))), world_grain(world_next(cell, vec2(1.0))), f.x), f.y);
}

#endif
