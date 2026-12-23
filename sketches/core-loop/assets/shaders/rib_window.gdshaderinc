// At the end of a wall its last rib stands between the lens and the ball. It opens round the ball and the crosshair, so
// the rest of the wall stays in the picture. What lies under the ball stays too, for its foot covers the open ground
// beneath it. For steep faces only, never for the floor, a machine or a thing. The shader that includes this has
// horde_sight_ball already.
// How far such a rib is open: 0 it is whole, 1 it is open.
global uniform float rib_pass;

bool rib_open(vec3 eye, mat4 view, mat4 lens, vec2 at, vec2 pixel) {
	if (rib_pass <= 0.0) {
		return false;
	}
	vec3 ball = (view * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	float share = eye.z / min(ball.z, -0.1);
	vec2 middle = vec2(0.5 * lens[0][0] * ball.x / max(-ball.z, 0.1), -0.05);
	float off = length((vec2(at.x * 2.0 - 1.0, 1.0 - at.y * 2.0) - middle) / vec2(0.72, 1.05));
	float open = rib_pass * (1.0 - smoothstep(0.88, 0.97, share)) * (1.0 - smoothstep(0.85, 1.0, off));
	return open * smoothstep(-1.1, -0.7, dot(eye - ball * share, view[1].xyz)) > fract(52.982 * fract(dot(pixel, vec2(0.06711, 0.00584))));
}
