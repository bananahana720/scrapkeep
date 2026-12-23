// What every plant gives way to: the lens itself, and the line from the lens to the ball.
// It goes by each dot's own distance, so a whole bank drawn as one mesh opens only where it is near.
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// A blade right before the lens is as tall as the picture: gone nearer than the first, whole from the second on.
const vec2 PLANT_LENS_M = vec2(1.2, 3.0);

float plant_dither(vec2 pixel) {
	return fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
}

bool plant_in_the_way(vec3 eye, mat4 view, vec2 pixel, bool shadow) {
	// In the shadow pass the eye is the sun's.
	if (shadow) {
		return false;
	}
	return plant_dither(pixel) >= smoothstep(PLANT_LENS_M.x, PLANT_LENS_M.y, length(eye)) || chase_cut(eye, view, pixel);
}
