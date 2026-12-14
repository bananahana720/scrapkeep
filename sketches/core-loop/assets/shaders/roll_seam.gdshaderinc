// Both the plated rim and its clear window meet at this off-centre brass seam.
// Use the unrotated shell coordinates so the two halves roll with the axle.
float roll_seam(vec3 position_on_shell) {
	return dot(normalize(position_on_shell), vec3(-0.32, 0.92, -0.22)) + 0.16;
}
