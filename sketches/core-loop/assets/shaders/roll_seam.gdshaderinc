// Both the plated rim and its clear window meet at this off-centre brass seam.
// Use the unrotated shell coordinates so the two halves roll with the axle.
float roll_seam(vec3 position_on_shell) {
	return dot(normalize(position_on_shell), vec3(-0.32, 0.92, -0.22)) + 0.16;
}

// Marks that tell one side of the shell from every other, so that even a still picture shows which way the ball lies:
// x a broad belt, y a narrower one, z a plate from another ball that breaks the broad belt, w below zero its seams, above
// zero the pale things: a round spot on that plate and a long scratch on the far side.
vec4 roll_marks(vec3 position_on_shell) {
	vec3 n = normalize(position_on_shell);
	float seam = roll_seam(n);
	float aa = max(fwidth(seam), 0.006);
	float broad = 1.0 - smoothstep(0.20 - aa, 0.20 + aa, abs(seam - 0.44));
	float narrow = 1.0 - smoothstep(0.12 - aa, 0.12 + aa, abs(seam + 0.58));
	// The plate: a rounded square, laid flat on the shell round this direction.
	const vec3 PLATE = vec3(0.2357, 0.4714, 0.8498);
	const vec3 PLATE_X = vec3(0.9636, 0.0, -0.2673);
	vec2 p = vec2(dot(n, PLATE_X), dot(n, cross(PLATE, PLATE_X)));
	vec2 q = abs(p) - vec2(0.42, 0.34);
	float edge = dot(n, PLATE) > 0.0 ? length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.05 : 1.0;
	float foreign = 1.0 - smoothstep(-aa, aa, edge);
	float seams = 1.0 - smoothstep(0.016 - aa, 0.016 + aa, abs(edge));
	// The scratch: on the far side from the plate, long, crooked, and thin at both ends.
	const vec3 SCRATCH = vec3(-0.4364, 0.2182, -0.8729);
	const vec3 SCRATCH_X = vec3(0.8944, 0.0, -0.4472);
	vec2 c = vec2(dot(n, SCRATCH_X), dot(n, cross(SCRATCH, SCRATCH_X)));
	float off = abs(c.y - 0.45 * c.x - 0.030 * sin(11.0 * c.x)) - 0.034 * (1.0 - abs(c.x) / 0.72);
	float scratch = dot(n, SCRATCH) > 0.0 && abs(c.x) < 0.72 ? 1.0 - smoothstep(-aa, aa, off) : 0.0;
	float spot = dot(n, PLATE) > 0.0 ? 1.0 - smoothstep(0.21 - aa, 0.21 + aa, length(p)) : 0.0;
	scratch = max(scratch, spot);
	return vec4(broad * (1.0 - foreign), narrow, foreign, max(seams, scratch) * (seams > scratch ? -1.0 : 1.0));
}

// The half that sets off the paint somebody chose: dark as always, but pale beside a paint that is dark itself.
vec3 roll_night(vec3 night, vec4 worn) {
	float light = dot(worn.rgb, vec3(0.2126, 0.7152, 0.0722));
	return mix(night, vec3(0.60, 0.55, 0.43), worn.a * (1.0 - smoothstep(0.045, 0.085, light)));
}

// Paint with the marks on it. The broad belt is dark because it runs over the light half, the narrower one ochre because it
// runs over the dark half: both stand out on the resting coat too. No red: on the ground red means danger.
vec3 roll_marked(vec3 paint, vec4 marks, vec3 belt) {
	const vec3 DARK = vec3(0.008, 0.020, 0.028);
	const vec3 OCHRE = vec3(0.479, 0.238, 0.027);
	const vec3 PLUM = vec3(0.065, 0.008, 0.030);
	const vec3 CREAM = vec3(0.86, 0.80, 0.66);
	paint = mix(paint, belt, marks.x);
	paint = mix(paint, OCHRE, marks.y);
	paint = mix(paint, PLUM, marks.z);
	return mix(paint, marks.w < 0.0 ? DARK : CREAM, abs(marks.w));
}

// The whole paint of a hand-built ball: a warm half and a dark half, two wide stripes from pole to pole, one stripe in the
// pilot's colour, and the marks. The resting coat and the rolling coat both draw this, so nothing changes as the ball starts.
// A paint the player chose, with alpha 1, takes the place of the orange.
vec3 roll_paint(vec3 position_on_shell, vec3 stripe, vec4 worn) {
	vec3 WARM = mix(vec3(0.90, 0.36, 0.05), worn.rgb, worn.a);
	vec3 NIGHT = roll_night(vec3(0.008, 0.020, 0.030), worn);
	const vec3 EDGE = vec3(0.90, 0.80, 0.55);
	vec3 n = normalize(position_on_shell);
	float seam = roll_seam(n);
	float aa = max(fwidth(seam), 0.006);
	const vec3 AXIS = vec3(-0.3203, 0.9209, -0.2202);
	vec3 side = normalize(cross(AXIS, vec3(0.0, 0.0, 1.0)));
	float across = abs(dot(n, cross(AXIS, side)));
	float wide = 1.0 - smoothstep(0.17 - aa, 0.17 + aa, across);
	float wide_edge = 1.0 - smoothstep(0.21 - aa, 0.21 + aa, across);
	float warm_side = smoothstep(-aa, aa, seam);
	vec3 paint = mix(NIGHT, WARM, warm_side);
	paint = mix(paint, EDGE, wide_edge);
	paint = mix(paint, mix(WARM, NIGHT, warm_side), wide);
	paint = mix(paint, stripe, 1.0 - smoothstep(0.075 - aa, 0.075 + aa, abs(seam + 0.21)));
	return roll_marked(paint, roll_marks(n), NIGHT);
}
