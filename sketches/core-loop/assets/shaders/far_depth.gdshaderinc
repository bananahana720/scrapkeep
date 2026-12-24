// The lens clips at 2.4 km. Land past 1.6 km is squeezed into the depth that is left,
// in the right order and without moving an outline.
const float DEPTH_KEEP_M = 1600.0;

vec4 far_place(vec4 seen, mat4 lens) {
	vec4 at = lens * seen;
	float deep = -seen.z;
	if (deep > DEPTH_KEEP_M) {
		vec4 last = lens * vec4(0.0, 0.0, -DEPTH_KEEP_M, 1.0);
		at.z = last.z / last.w * (DEPTH_KEEP_M / deep) * at.w;
	}
	return at;
}

// How far along the eye's way a drawn depth stands, with the squeeze undone. `view` is the way as the lens sees it.
float far_behind(float depth, vec2 screen, vec3 view, mat4 lens, mat4 unlens) {
	vec4 last = lens * vec4(0.0, 0.0, -DEPTH_KEEP_M, 1.0);
	float edge = last.z / last.w;
	float deep = DEPTH_KEEP_M * edge / max(depth, 1.0e-9);
	if (depth > edge) {
		vec4 at = unlens * vec4(screen * 2.0 - 1.0, depth, 1.0);
		deep = -at.z / at.w;
	}
	return deep * length(view) / max(-view.z, 0.001);
}
