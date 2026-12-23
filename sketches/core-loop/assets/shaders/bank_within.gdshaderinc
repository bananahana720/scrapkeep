// Ground is not drawn from below, so a lens in a bank would see the sky and the land outside the park through it. Where
// its line stays in the ground this far, they are dark stone. Where it comes out sooner, the player looks over the bank.
// Lens XZ, distance down to the pod's contact plane, and cut strength.
global uniform vec4 cliff_cut;
global uniform float cliff_lens_y;
// The height of the ground every 2 m, the first one 800 m north-west of the middle.
global uniform sampler2D cliff_heights : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D bank_strata : source_color, repeat_enable, filter_linear_mipmap;

const float WITHIN_M = 9.0;
const int WITHIN_STEPS = 6;
const float WITHIN_EDGE_M = 0.2;

// 1 where the lens looks this way through its bank, 0 where it looks out of it.
float bank_within(vec3 way) {
	float within = cliff_cut.w;
	for (int i = 1; i <= WITHIN_STEPS && within > 0.0; i++) {
		vec3 on = vec3(cliff_cut.x, cliff_lens_y, cliff_cut.z) + way * (WITHIN_M / float(WITHIN_STEPS) * float(i));
		within *= smoothstep(0.0, WITHIN_EDGE_M, textureLod(cliff_heights, (on.xz + 801.0) / 1602.0, 0.0).r - on.y);
	}
	return within;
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
