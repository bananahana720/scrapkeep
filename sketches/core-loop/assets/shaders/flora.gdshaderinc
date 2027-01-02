// What every plant surface shares: wind, the bend away from the ball and the
// dithered hand-over between steps of detail. Vertex data comes from
// tools/blender/plants/models.py.
#include "res://assets/shaders/plant_lens.gdshaderinc"
#include "res://assets/shaders/wall_carries.gdshaderinc"
#include "res://assets/shaders/painted.gdshaderinc"

uniform vec4 ball = vec4(0.0);		// centre, radius; 0 radius = no ball
uniform vec2 near_fade = vec2(-2.0, -1.0);	// this step appears across these metres
uniform vec2 far_fade = vec2(1e6, 1e6);		// and is gone across these
uniform float sway = 0.05;		// metres a free tip travels in a gust
uniform float flutter = 0.006;
uniform float bend = 0.0;		// metres a tip gives way to the ball

varying flat vec2 fade;
varying flat float gone;	// its wall is not drawn. The shadow stays, for the ground it falls on may be in sight

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float far = distance(origin, MAIN_CAM_INV_VIEW_MATRIX[3].xyz);	// as the engine measures it to drop a batch
	gone = float(wall_carries(origin));
	fade = vec2(smoothstep(near_fade.x, near_fade.y, far), smoothstep(far_fade.x, far_fade.y, far));
	if (fade.x <= 0.0 || fade.y >= 1.0) {
		VERTEX = vec3(0.0);
	} else {
		vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec2 wind = vec2(0.82, 0.57);
		float across = dot(origin.xz, vec2(-wind.y, wind.x));
		// Gusts are patches that travel downwind, so neighbours never nod in step.
		float gust = (0.5 + 0.5 * sin(dot(origin.xz, wind) * 0.13 - TIME * 1.15))
				* (0.6 + 0.4 * sin(across * 0.09 + TIME * 0.43));
		float phase = UV2.y * TAU;
		float free = UV2.x * UV2.x;
		float nod = sin(TIME * (1.5 + UV2.y) + phase + origin.x * 0.7);
		vec3 push = vec3(wind.x, 0.0, wind.y) * free * sway * (0.25 + gust + nod * (0.18 + 0.3 * gust));
		float shake = sin(TIME * 8.3 + phase * 5.0 + dot(world, vec3(9.0, 11.0, 7.0))) * flutter * UV2.x * (0.35 + gust);
		push += vec3(shake * 0.6, shake, -shake * 0.5);
		if (ball.w > 0.0) {
			vec3 away = world - ball.xyz;
			float near = (1.0 - smoothstep(ball.w * 0.7, ball.w * 2.0, length(away.xz))) * (1.0 - smoothstep(1.0, 2.0, abs(away.y)));
			push.xz += normalize(away.xz + vec2(1e-4)) * near * bend * UV2.x;
			push.y -= near * bend * 0.6 * UV2.x;
		}
		push.y -= dot(push.xz, push.xz) * 0.6;
		VERTEX += transpose(mat3(MODEL_MATRIX)) * push / dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	}
}

bool plant_hidden(vec3 eye, mat4 view, vec2 pixel, bool shadow) {
	float dither = plant_dither(pixel);
	return dither >= fade.x || dither < fade.y || (!shadow && (gone > 0.5)) || plant_in_the_way(eye, view, pixel, shadow);
}
