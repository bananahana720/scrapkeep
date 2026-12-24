shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// UV2 carries lamp intensity and the phase along the pressure pipe.
instance uniform float stroke = 0.;
instance uniform float lit = 1.;
instance uniform float motion = 1.;
instance uniform float follow = 0.;
// A post before the lens opens down to its foot. The hole itself keeps what lies under the ball, for it may be deck.
instance uniform float post = 0.;
// How much of it has gone out of the way of the lens.
instance uniform float rout_fade = 0.;

void vertex() {
	// A seal stays readable from a side path. The lock itself is fixed to the pipe.
	if (follow > .5) {
		vec3 view = INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz;
		vec3 local = transpose(mat3(MODEL_MATRIX)) * view;
		float phase = TIME * 1.7 + MODEL_MATRIX[3].x;
		float facing = length(local.xz) > .001 ? -atan(local.x, local.z) : 0.;
		float turn = facing + .37 * motion * sin(phase);
		mat2 drift = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
		VERTEX.xz = drift * VERTEX.xz;
		NORMAL.xz = drift * NORMAL.xz;
	}
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec3 sight_at = VERTEX;
	if (post > .5) {
		vec3 ball = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.)).xyz;
		sight_at += VIEW_MATRIX[1].xyz * max(dot(ball - VERTEX, VIEW_MATRIX[1].xyz), 0.);
	}
	if (!IN_SHADOW_PASS && chase_cut(sight_at, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	if (!IN_SHADOW_PASS && rout_fade > 0. && fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584)))) < rout_fade) { discard; }
	vec2 p = UV * 18.;
	float speckle = (hash(floor(p)) - 0.5) * (1. - smoothstep(0.4, 2., length(fwidth(p))));
	vec3 paint = COLOR.rgb * (1. + speckle * .16);
	float bulb = max(0., UV2.x);
	float pulse = .5 + .5 * cos(6.283185 * (UV2.y - TIME * .57));
	float chase = mix(.68, .24 + .76 * pulse * pulse, motion);
	float lamp = lit * (chase + stroke * 1.6);
	ALBEDO = paint * mix(1., .28 + lit * .55, min(1., bulb));
	ROUGHNESS = .44 + speckle * .12;
	METALLIC = mix(.25, .02, min(1., bulb));
	EMISSION = paint * (bulb * lamp * 2.6 + .10);
}
