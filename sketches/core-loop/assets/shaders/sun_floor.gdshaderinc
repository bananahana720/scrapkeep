// A low sun draws fine lines across a floor it lights: the floor shades itself, because one
// texel of the sun's shadow map spans more depth on a floor seen that flat than the bias covers.
// So in the sun's shadow pass only, a floor is drawn a little farther from the sun than it
// stands. A shadow's outline does not move with it: moving along the light changes depth only.
// What a floor would have shaded within that distance behind itself is lit.

// In texels of level ground. At the Dam's 8 degrees this is 16 texels of depth, the least of
// 8, 16, 24 and 32 that keeps the lines there under 2 %. It grows as the sun sinks, and shrinks
// as it climbs: a little under 8 at 16 degrees, 2 at 48.
const float SUN_FLOOR_TEXELS = 2.25;

// Metres along the sun's ray. Zero for a lamp: only the sun's projection has no perspective.
float sun_floor_drop(mat4 projection, mat4 sun_view) {
	if (projection[3][3] < 0.5) {
		return 0.0;
	}
	// A split is drawn in half of the 4096 map, 2048 texels on its short side.
	float texel = 2.0 / projection[0][0] / 2048.0;
	// The higher the sun, the less depth a texel of level ground spans.
	float height = clamp(sun_view[2].y, 0.1, 1.0);
	return SUN_FLOOR_TEXELS * texel * sqrt(1.0 - height * height) / height;
}
