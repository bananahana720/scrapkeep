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
