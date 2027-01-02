shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Glass that is hot enough to run, on the end of a pipe. It glows from within: straw-yellow where one looks through the
// middle, ember towards the skin, and dull on the side that the night air cools first. The model is one metre across.
#include "res://assets/shaders/world_patch.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform vec3 straw : source_color = vec3(1.0, 0.80, 0.36);
uniform vec3 ember : source_color = vec3(1.0, 0.40, 0.07);
uniform vec3 chill : source_color = vec3(0.23, 0.095, 0.05);
uniform float motion = 1.0;
// Which way it is swung aside, in its own widths, by the wind of a ball that goes by.
instance uniform vec3 push = vec3(0.0);
// 1 while it is small and still hangs together at the neck like a pear, 0 when it is round.
instance uniform float pear = 0.0;

varying vec3 at;
varying vec3 eye;
varying flat float own;

void vertex() {
	vec3 place = MODEL_MATRIX[3].xyz;
	own = fract(place.x * 0.137 + place.z * 0.219);
	float t = TIME * motion + own * 40.0;
	// It hangs from its neck: what is farthest from that sinks and swings the most, and never quite settles.
	float loose = smoothstep(-0.45, 0.45, VERTEX.y - 0.6 * VERTEX.z);
	vec3 axis = normalize(vec3(0.0, 0.46, -0.38));
	float along = dot(VERTEX, axis);
	VERTEX -= (VERTEX - axis * along) * pear * 0.52 * (1.0 - smoothstep(-0.40, 0.30, along));
	VERTEX += axis * pear * 0.12 * loose;
	// Four and a half swings in six seconds. The far end comes a quarter of a second after the neck.
	float late = t * 4.4 - 1.1 * loose;
	VERTEX.y -= (0.060 + 0.022 * sin(late)) * loose;
	VERTEX.x += 0.030 * sin(late * 0.5 + 1.0) * loose;
	VERTEX.xz *= 1.0 + 0.030 * sin(late + VERTEX.y * 3.0) * (1.0 - abs(VERTEX.y) * 1.6);
	// Pushed aside it bends from the neck, and sinks as far as that takes it.
	VERTEX += push * loose * (0.5 + 0.5 * loose);
	VERTEX.y -= dot(push, push) * 0.6 * loose;
	at = VERTEX;
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	float t = TIME * motion + own * 40.0;
	vec3 ray = normalize(at - eye);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// How near the sight line goes past the heart, which lies a little low.
	vec3 heart = vec3(0.03 * sin(t * 0.7), -0.07 + 0.02 * sin(t * 1.3), 0.02);
	vec3 to_heart = heart - at;
	float past = length(to_heart - ray * dot(to_heart, ray));
	float core = exp(-past * past * 17.0);
	// Cords: threads of thicker glass that wind through it, seen a hand deep.
	vec3 deep = at + ray * 0.16;
	float wind = atan(deep.x, deep.z) * 1.5915 + deep.y * 5.0;
	float cords = world_patch(vec2(wind * 1.6 + own * 30.0, deep.y * 9.0 - t * 0.05));
	cords = smoothstep(0.55, 0.95, cords) * (0.4 + 0.6 * facing);
	// The skin cools from the top and from one side, in a patch with a ragged edge that creeps.
	vec3 side = normalize(vec3(0.62, 0.62, -0.45));
	float cold = dot(normalize(at + 0.0001), side) + 0.55 * (world_patch(at.xy * 5.0 + own * 9.0) - 0.5) + 0.3 * (world_patch(at.zy * 11.0 + t * 0.06) - 0.5);
	cold = smoothstep(0.34, 0.92, cold);
	float neck = smoothstep(-0.36, -0.56, dot(at, normalize(vec3(0.0, 1.36, -1.12))));
	cold = max(cold, neck * 0.9);
	float heat = clamp(core * 1.15 + 0.16 * cords, 0.0, 1.0);
	vec3 inside = mix(ember * 0.72, straw * 1.12, smoothstep(0.10, 0.95, heat));
	// Thick glass at the edge of the ball: a dark line, and right at the rim the light that runs round in it.
	float edge = 1.0 - facing;
	inside *= 1.0 - 0.38 * smoothstep(0.45, 0.82, edge);
	inside += ember * 0.9 * smoothstep(0.80, 0.97, edge) * (1.0 - 0.7 * cold);
	vec3 skin = mix(inside, chill * (0.5 + 1.1 * core) + inside * 0.16, cold * 0.86);
	ALBEDO = mix(vec3(0.10, 0.03, 0.015), vec3(0.05, 0.045, 0.04), cold);
	EMISSION = skin;
	ROUGHNESS = 0.07 + 0.1 * cold;
	SPECULAR = 0.6;
}
