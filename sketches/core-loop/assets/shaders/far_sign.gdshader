shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

// The mine far behind the first lip: dull iron, a stone winding house, and a wheel that turns. Nothing on it shines.
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/far_pillar.gdshaderinc"
#include "res://assets/shaders/bank_within.gdshaderinc"

uniform bool turns = false;
// The cage goes down, stands, comes up and stands again: seconds for the whole round, and turns of the wheel one way.
const float ROUND_S = 90.0;
const float WINDS = 4.5;

varying vec3 place;
varying vec3 face;
varying float tone;

void vertex() {
	vec3 at = VERTEX;
	vec3 n = NORMAL;
	if (turns) {
		// Starts and stops softly, for a cage hangs on it.
		float t = abs(fract(TIME / ROUND_S) * 2.0 - 1.0);
		float a = TAU * WINDS * smoothstep(0.04, 0.96, t);
		mat2 roll = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		at.xy = roll * at.xy;
		n.xy = roll * n.xy;
	}
	place = (MODEL_MATRIX * vec4(at, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * n;
	tone = UV.x;
	POSITION = far_place(VIEW_MATRIX * vec4(place, 1.0), PROJECTION_MATRIX);
}

void fragment() {
	vec3 n = normalize(face);
	float worn = world_patch(vec2(dot(place.xz, vec2(0.7, 0.7)) / 3.0, place.y / 7.0));
	vec3 iron = mix(vec3(0.060, 0.050, 0.044), vec3(0.150, 0.075, 0.042), worn);
	vec3 roof = vec3(0.120, 0.085, 0.070);
	vec3 wall = vec3(0.250, 0.225, 0.195) * (0.75 + 0.4 * worn);
	vec3 base = tone < 0.25 ? iron : (tone < 0.75 ? roof : wall);
	vec3 light = sun_colour * sun_energy * max(dot(n, sun_way), 0.0) + open_light(n);
	ALBEDO = seen_from_afar(base * light, place, CAMERA_POSITION_WORLD, TIME);
	ALBEDO = behind_bank(ALBEDO, (VIEW_MATRIX * vec4(place, 1.0)).xyz, INV_VIEW_MATRIX);
}
