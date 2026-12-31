// Powder smoke and rock dust of a blast, all puffs in one draw. Each puff flies, grows and thins out as a
// function of `clock` alone, so nothing is moved from outside and the same clock is the same cloud.
//   MODEL_MATRIX[0] speed at the start, [1] radius at the start and at the end, then how fast it rises
//   MODEL_MATRIX[2] the height of the ground or water it stands on, 1 if it thins out towards that, 1 where the bed can flood
//   INSTANCE_CUSTOM  when it starts, how long it lives, its own number, how thick it is
#include "res://assets/shaders/horde_effects.gdshaderinc"

// Reading how far the scene behind is costs the whole picture time, also when no puff is seen. Only the blast does.
#ifdef FEELS_THE_SCENE
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
#endif
// One random number a texel. Read between texels it is the noise of the wisps.
uniform sampler2D lattice : filter_linear, repeat_enable;
uniform float clock = -1.0;
uniform float drag = 1.1;
// How high the place lies that such heights are counted from.
uniform float foot_y = 0.0;
// Whether the bed is under water, and whether this cloud is what is thrown up there or what is left on dry ground.
uniform float flooded = 0.0;
uniform float splashes = 0.0;

varying float age;
varying flat float seed;
varying flat float thick;
varying flat float radius;
varying flat float there;
varying flat vec2 stands_on;
varying vec3 puff_view;

float dust_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return textureLod(lattice, (i + u + 0.5) / vec2(textureSize(lattice, 0)), 0.0).r;
}

void vertex() {
	float gone = clock - INSTANCE_CUSTOM.x;
	age = gone / INSTANCE_CUSTOM.y;
	seed = INSTANCE_CUSTOM.z;
	thick = INSTANCE_CUSTOM.w;
	stands_on = MODEL_MATRIX[2].xy;
	float t = max(gone, 0.0);
	vec3 middle = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz * (1.0 - exp(-drag * t)) / drag;
	middle.y += MODEL_MATRIX[1].z * t;
	radius = mix(MODEL_MATRIX[1].x, MODEL_MATRIX[1].y, 1.0 - exp(-2.2 * clamp(age, 0.0, 1.0)));
	vec3 puff_middle = (VIEW_MATRIX * vec4(middle, 1.0)).xyz;
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	// It comes and goes with its age, and the metres in front of the lens stay clear.
	there = step(0.0, age) * smoothstep(0.0, 0.07, age) * (1.0 - smoothstep(0.4, 1.0, age)) * smoothstep(4.0, 12.0, -puff_middle.z);
	float wet = MODEL_MATRIX[2].z * flooded;
	there *= mix(1.0 - wet, wet, splashes);
	// A puff that nobody can see has no size, so it costs no pixel.
	puff_view = puff_middle + (there > 0.004 ? vec3(VERTEX.xy * radius, 0.0) : vec3(0.0));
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
	float soft = 1.0;
#ifdef FEELS_THE_SCENE
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	float behind = puff_view.z - hit.z / hit.w;
	soft = smoothstep(0.0, radius * 0.7, behind);
#endif
	// By its height alone, so that neither the ground nor water, which is no part of the depth, cuts it off flat.
	float over = (INV_VIEW_MATRIX * vec4(puff_view, 1.0)).y - foot_y - stands_on.x;
	soft *= mix(1.0, smoothstep(0.0, radius * 0.6, over), min(1.0, stands_on.y));
	// The ball and the pilot stay clear.
	float clear = horde_coverage(puff_view, horde_ball_view);
	ALBEDO = seen;
	ALPHA = clamp(body * there * thick * soft * clear, 0.0, 0.92);
}
