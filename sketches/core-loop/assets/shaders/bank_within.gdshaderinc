// Ground is not drawn from below, so a lens in a bank would see the sky and the land outside the park through it. They
// are dark stone where its line stays in the ground for WITHIN_M and a lens on top of the bank would see ground too.
// Everywhere else the player looks over the bank. Nothing is looked up while the lens is free: cliff_bank.z is 0.
// Lens XZ, distance down to the pod's contact plane, and cut strength.
global uniform vec4 cliff_cut;
// The lens's height, the height just over the ground there, and how far all this holds. Deep in a wall the second one is
// lower than the first: from the top of a wall one looks over everything, so there the place to look from is the ball.
global uniform vec3 cliff_bank;
global uniform vec4 horde_sight_ball;
// The height of the ground every 2 m, the first one 800 m north-west of the middle.
global uniform sampler2D cliff_heights : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D bank_strata : source_color, repeat_enable, filter_linear_mipmap;

const float WITHIN_M = 9.0;
const int WITHIN_STEPS = 6;
const float WITHIN_EDGE_M = 0.05;
const int TOP_STEPS = 20;
const float TOP_FIRST_M = 0.3;
const float TOP_GROWS = 1.3;
const float TOP_ADDS_M = 0.15;
const float TOP_EDGE_M = 0.15;

float over_ground(vec3 at) {
	return at.y - textureLod(cliff_heights, (at.xz + 801.0) / 1602.0, 0.0).r;
}

// 1 where the lens looks this way through its bank, 0 where it looks out of it.
float bank_within(vec3 way) {
	float within = cliff_cut.w * cliff_bank.z;
	float over = -WITHIN_EDGE_M;
	for (int i = 1; i <= WITHIN_STEPS && within > 0.0; i++) {
		over = max(over, over_ground(vec3(cliff_cut.x, cliff_bank.x, cliff_cut.z) + way * (WITHIN_M / float(WITHIN_STEPS) * float(i))));
		within *= float(over < 0.0);
	}
	if (within <= 0.0) {
		return 0.0;
	}
	vec3 from = cliff_bank.y < cliff_bank.x ? horde_sight_ball.xyz : vec3(cliff_cut.x, cliff_bank.y, cliff_cut.z);
	float top = TOP_EDGE_M;
	float far = TOP_FIRST_M;
	for (int i = 0; i < TOP_STEPS && top > 0.0; i++) {
		top = min(top, over_ground(from + way * far));
		far = far * TOP_GROWS + TOP_ADDS_M;
	}
	return within * smoothstep(0.0, WITHIN_EDGE_M, -over) * (1.0 - smoothstep(0.0, TOP_EDGE_M, top));
}

// World-locked stone, shaded.
vec3 bank_stone(vec3 way) {
	vec2 floor_xz = cliff_cut.xz + way.xz * (cliff_cut.y / max(abs(way.y), 0.03));
	return vec3(0.009, 0.006, 0.006) + texture(bank_strata, floor_xz * 0.095).rgb * vec3(0.085, 0.057, 0.044);
}

vec3 behind_bank(vec3 colour, vec3 seen, mat4 lens) {
	vec3 way = normalize((lens * vec4(seen, 0.0)).xyz);
	float within = bank_within(way);
	return within > 0.0 ? mix(colour, bank_stone(way), within) : colour;
}
