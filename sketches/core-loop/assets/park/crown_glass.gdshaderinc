// The black glass that lightning left in the Crown's spire, and the light in it. The needle's crack and the veins of
// its two halves share it.
#ifndef SCRAPKEEP_CROWN_GLASS
#define SCRAPKEEP_CROWN_GLASS
#include "res://assets/park/highdraft_surface.gdshaderinc"

// The Wardens' lamps, in linear light: pale in the middle of the crack, deep along its lips.
uniform vec3 lamp = vec3(0.66, 1.0, 0.29);
uniform vec3 lamp_deep = vec3(0.36, 0.72, 0.05);

const vec3 GLASS = vec3(0.0044, 0.0033, 0.0080);

float glass_grain(float cell) {
	return fract(sin(cell * 12.9898) * 43758.5453);
}

// Chance along the crack, 0 to 1, with a corner at every whole number: glass breaks, it does not flow.
float glass_lumps(float y) {
	return mix(glass_grain(floor(y)), glass_grain(floor(y) + 1.0), fract(y));
}

// The scans of the granite walls give the glass its breaks, its lumps and its relief. `at_m` is across the crack and up.
struct GlassScan {
	// About 1 on the open face, near 0 in a break.
	float body;
	vec3 slope;
};

GlassScan glass_scan(vec2 at_m, vec3 across_way) {
	vec2 dx = dFdx(at_m);
	vec2 dy = dFdy(at_m);
	WorldScan face = world_cut(HIGH_FACE, at_m / 7.0, dx / 7.0, dy / 7.0, across_way, -WORLD_Y, 0.5);
	WorldScan grain = world_cut(HIGH_GRAIN, at_m / 1.6, dx / 1.6, dy / 1.6, across_way, -WORLD_Y, 0.5);
	const vec3 LUMA = vec3(0.33, 0.45, 0.22);
	GlassScan scan;
	scan.body = dot(face.ah.rgb / vec3(0.305, 0.276, 0.239), LUMA) * mix(1.0, dot(grain.ah.rgb / vec3(0.150, 0.111, 0.077), LUMA), 0.45);
	scan.slope = face.slope * 1.6 + grain.slope * 0.9;
	return scan;
}

// A thin hot core, uneven like the glass itself, and round it glass that only passes some of the light on. The breaks
// stay dark. `middle` is 1 in the middle of the crack and 0 at its lip.
vec3 glass_light(float up_m, float middle, GlassScan scan) {
	float lump = glass_lumps(up_m / 2.3) * 0.6 + glass_lumps(up_m / 0.55 + 7.0) * 0.4;
	float burn = mix(0.10, 1.0, smoothstep(0.25, 0.75, lump));
	float clear = smoothstep(0.45, 1.35, scan.body);
	float core = pow(middle, mix(5.0, 1.8, burn)) * mix(0.25, 1.0, clear);
	float halo = pow(middle, 0.8) * mix(0.05, 1.0, clear * clear);
	return lamp_deep * halo * mix(0.10, 0.42, burn) + lamp * core * mix(0.25, 1.5, burn);
}
#endif
