shader_type spatial;
render_mode cull_back;

// This rock stands in for the solid ground and behind it there is nothing. So it does not open the
// whole near field as scenery does, only a window the size of the ball where it hides the ball.

#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/rib_window.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"

global uniform vec4 cliff_cut;
// How far the ground before the lens is gone while the lens goes through it: 0 none, 1 all of it.
global uniform float chase_pass;
// The height of the solid ground every 2 m, the first one 800 m north-west of the middle.
uniform sampler2D solid : filter_nearest, repeat_disable, hint_default_black;

varying vec3 v_world;

bool in_solid(vec3 at) {
	return texelFetch(solid, clamp(ivec2(round(at.xz * 0.5)) + 400, ivec2(0), ivec2(800)), 0).r > at.y + 0.5;
}

// Whether a lens in the rock looks at this face through the rock and not across open air.
bool seen_from_within(vec3 lens) {
	vec3 back = lens - v_world;
	float far = length(back);
	back /= far;
	return in_solid(v_world + back * min(8.0, far * 0.6)) && in_solid(v_world + back * min(16.0, far * 0.8))
			&& in_solid(v_world + back * min(28.0, far));
}

bool hides_ball(vec3 eye, mat4 view, vec2 pixel) {
	vec3 ball = (view * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	if (horde_sight_ball.w <= 0.0 || ball.z >= -0.1 || eye.z <= ball.z || dot(eye - ball, view[1].xyz) < -0.6 * horde_sight_ball.w) {
		return false;
	}
	float share = eye.z / ball.z;
	float off = length(eye.xy - ball.xy * share) / (horde_sight_ball.w * share);
	return smoothstep(1.02, 1.1, off) <= fract(52.982 * fract(dot(pixel, vec2(0.06711, 0.00584))));
}

// A lens on its way through the ground would have it right across the picture. It goes before the lens gets there.
bool gives_way(vec3 eye, mat4 view, vec2 pixel) {
	float share = eye.z / min((view * vec4(horde_sight_ball.xyz, 1.0)).z, -0.1);
	return chase_pass * (1.0 - smoothstep(0.75, 0.9, share)) > fract(52.982 * fract(dot(pixel, vec2(0.06711, 0.00584))));
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// The lens is in the rock. The wall before it is gone from behind, so the sides of its ledges go too.
	if (!IN_SHADOW_PASS) {
		if (cliff_cut.w > 0.0 && seen_from_within(CAMERA_POSITION_WORLD)) {
			discard;
		}
		if (hides_ball(VERTEX, VIEW_MATRIX, FRAGCOORD.xy) || gives_way(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)
				|| rib_open(VERTEX, VIEW_MATRIX, PROJECTION_MATRIX, SCREEN_UV, FRAGCOORD.xy)) {
			discard;
		}
	}
	// Broken edges stay hard. Faces that lie almost alike flow into each other.
	vec3 face = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	face *= sign(dot(face, VIEW));
	vec3 lie = normalize(mix(face, NORMAL, smoothstep(0.80, 0.94, dot(face, NORMAL))));
	// Sand lies deep in the sheltered back of a ledge and thins out unevenly towards its edge.
	float drift = world_patch(v_world.xz * 0.7) + 0.5 * world_patch(v_world.xz * 2.3) - 0.75;
	float cover = 0.85 * smoothstep(0.02, 0.38, 1.0 - COLOR.r + 0.45 * drift);
	Surface rock = world_rock(v_world, normalize((INV_VIEW_MATRIX * vec4(lie, 0.0)).xyz), cover, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(rock.normal, 0.0)).xyz);
	// Where a panel came off the rock is young, paler and has no dark varnish yet.
	vec3 young = mix(rock.albedo, vec3(0.46, 0.29, 0.20), 0.55);
	ALBEDO = mix(rock.albedo, young, COLOR.g) * mix(0.5, 1.0, COLOR.r);
	AO = rock.occlusion * COLOR.r;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
