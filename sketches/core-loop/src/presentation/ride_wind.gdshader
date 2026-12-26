shader_type canvas_item;
// See ride_wind.gd. Each of the rays from the middle of the picture carries one streak that runs outward.

uniform float blows = 0.0;
uniform float ran = 0.0;

const float RAYS = 110.0;
// From the middle to the middle of a side is 1.
const float FREE = 0.72;
const float LONG = 0.34;
const vec3 AIR = vec3(0.96, 0.94, 0.88);

float dice(float n) {
	return fract(sin(n * 91.345) * 47453.545);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float far = length(p);
	float turn = (atan(p.y, p.x) / TAU + 0.5) * RAYS;
	float ray = floor(turn);
	// How far beside its ray this point lies, in pixels, so a streak is as thin outside as inside.
	float beside = abs(fract(turn) - 0.5 - 0.5 * (dice(ray + 7.0) - 0.5));
	float pixels = beside / RAYS * TAU * far * 0.5 / max(SCREEN_PIXEL_SIZE.y, 0.0001);
	float run = fract(ran * mix(0.8, 1.4, dice(ray + 3.0)) + dice(ray));
	float head = mix(FREE, 1.6 + LONG, run);
	float along = (head - far) / LONG;
	float streak = step(0.0, along) * step(along, 1.0) * (1.0 - along);
	float thin = 1.0 - smoothstep(0.8, 2.2, pixels);
	float room = smoothstep(FREE, 1.05, far);
	float lit = step(dice(ray + 13.0), blows * 0.6);
	COLOR = vec4(AIR, streak * thin * room * lit * 0.5 * smoothstep(0.0, 0.2, blows));
}
