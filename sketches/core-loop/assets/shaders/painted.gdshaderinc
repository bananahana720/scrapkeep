// The paint a mesh carries on its corners. At a thin edge smoothed over several samples a colour is read
// beyond the triangle and runs far outside 0..1; a roughness or a brightness built on it then flashes white
// or black. A test for an unpainted mesh reads the raw COLOR.
#ifndef SCRAPKEEP_PAINTED
#define SCRAPKEEP_PAINTED

vec4 paint_in_range(vec4 paint) {
	return clamp(paint, 0.0, 1.0);
}

#endif
