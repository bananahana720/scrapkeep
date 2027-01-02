// What hangs on a wall goes with its rock. A lens in the rock sees neither the wall nor what the wall carries, while
// what stands on the ground before the wall stays. On ground over the lens a thing goes too, for that ground is not drawn
// from below. Asked once for each thing, so none is ever cut in two.
global uniform vec4 cliff_cut;
global uniform vec3 cliff_bank;
global uniform sampler2D cliff_heights : filter_linear, repeat_disable, hint_default_black;

// A thing lower than this over the lowest ground beside it stands on that ground.
const float STANDS_M = 1.5;
const float BESIDE_M = 2.0;
const float IN_ROCK_M = 0.1;
const float LOWER_M = 0.5;

float above(vec3 at) {
	return at.y - textureLod(cliff_heights, (at.xz + 801.0) / 1602.0, 0.0).r;
}

bool wall_carries(vec3 home) {
	if (cliff_cut.w <= 0.0 || cliff_bank.z <= 0.0) {
		return false;
	}
	float stands = max(max(above(home + vec3(BESIDE_M, 0.0, 0.0)), above(home - vec3(BESIDE_M, 0.0, 0.0))),
			max(above(home + vec3(0.0, 0.0, BESIDE_M)), above(home - vec3(0.0, 0.0, BESIDE_M))));
	bool hangs = stands > STANDS_M || cliff_bank.x < home.y - LOWER_M;
	vec3 way = vec3(cliff_cut.x, cliff_bank.x, cliff_cut.z) - home;
	float far = length(way);
	way /= max(far, 0.01);
	return hangs && above(home + way * min(2.5, far * 0.6)) < 0.0
			&& above(home + way * min(8.0, far * 0.9)) < -IN_ROCK_M;
}

// The same for a face that runs on into the rock: gone for a lens in the rock as far as only rock lies between the two.
bool lies_in_rock(vec3 at) {
	if (cliff_cut.w <= 0.0 || cliff_bank.z <= 0.0) {
		return false;
	}
	vec3 way = vec3(cliff_cut.x, cliff_bank.x, cliff_cut.z) - at;
	float far = length(way);
	way /= max(far, 0.01);
	return above(at + way * min(2.5, far * 0.6)) < 0.0 && above(at + way * min(8.0, far * 0.9)) < 0.0;
}
