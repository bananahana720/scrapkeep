// The colour of the Islands' ropes, one for the great ropes and the hoops on the wheels: undyed hemp, and dark brown tar
// that has soaked into the strands themselves.
vec3 island_hemp(vec3 fibre, float tar) {
	return mix(fibre * vec3(1.0, 0.95, 0.86), fibre * vec3(0.20, 0.17, 0.15), tar);
}
