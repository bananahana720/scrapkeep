shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// Powder smoke and rock dust of a blast, all puffs in one draw. Each puff flies, grows and thins out as a
// function of `clock` alone, so nothing is moved from outside and the same clock is the same cloud.
//   MODEL_MATRIX[0] speed at the start, [1] radius at the start and at the end, then how fast it rises
//   INSTANCE_CUSTOM  when it starts, how long it lives, its own number, how thick it is
#include "res://assets/shaders/horde_effects.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform float clock = -1.0;
uniform float drag = 1.1;

varying float age;
varying flat float seed;
varying flat float thick;
varying flat float radius;
varying vec3 puff_view;

float dust_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float dust_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 j = floor(i + 1.5);
	return mix(mix(dust_hash(i), dust_hash(vec2(j.x, i.y)), u.x),
		mix(dust_hash(vec2(i.x, j.y)), dust_hash(j), u.x), u.y);
}

void vertex() {
	float gone = clock - INSTANCE_CUSTOM.x;
	age = gone / INSTANCE_CUSTOM.y;
	seed = INSTANCE_CUSTOM.z;
	thick = INSTANCE_CUSTOM.w;
	float t = max(gone, 0.0);
	vec3 middle = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * (1.0 - exp(-drag * t)) / drag;
	middle.y += MODEL_MATRIX[1].z * t;
	radius = mix(MODEL_MATRIX[1].x, MODEL_MATRIX[1].y, 1.0 - exp(-2.2 * clamp(age, 0.0, 1.0)));
	vec3 puff_middle = (VIEW_MATRIX * vec4(middle, 1.0)).xyz;
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	bool there = age >= 0.0 && age < 1.0;
	// A puff that is not there has no size, so it costs no pixel.
	puff_view = puff_middle + (there ? vec3(VERTEX.xy * radius, 0.0) : vec3(0.0));
	POSITION = PROJECTION_MATRIX * vec4(puff_view, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r >= 1.0) {
		discard;
	}
	vec2 flow = p * 1.9 + vec2(seed * 19.0, seed * 11.0 + age * 1.3);
	float wisp = dust_noise(flow) * 0.55 + dust_noise(flow * 2.3 + 7.3) * 0.3 + dust_noise(flow * 5.1 + 1.7) * 0.15;
	float edge = r + (wisp - 0.5) * 0.75;
	float body = (1.0 - smoothstep(0.3, 0.92, edge)) * (1.0 - smoothstep(0.72, 0.99, r));
	// The lit crest is lighter than the ground and the belly darker, so the cloud stands out from both.
	float side = smoothstep(-0.8, 0.8, p.x * 0.5 - p.y * 0.8 + (wisp - 0.5) * 1.1);
	vec3 seen = COLOR.rgb * mix(0.45, 1.35, side);
	float life = smoothstep(0.0, 0.07, age) * (1.0 - smoothstep(0.4, 1.0, age));
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	float behind = puff_view.z - hit.z / hit.w;
	float soft = smoothstep(0.0, radius * 0.35, behind);
	// The ball and the pilot stay clear, and so do the metres in front of the lens.
	float clear = horde_coverage(puff_view, horde_ball_view) * smoothstep(4.0, 12.0, -puff_view.z);
	ALBEDO = seen;
	ALPHA = clamp(body * life * thick * soft * clear, 0.0, 0.92);
}
