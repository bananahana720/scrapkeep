shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

// Cliff pines on the far pillars. The wind has bent them all one way for ages, and a little more in each gust.
#include "res://assets/shaders/bank_within.gdshaderinc"
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/far_pillar.gdshaderinc"

const vec2 LEAN_WAY = vec2(0.92, 0.39);
uniform float sway = 1.0;

varying vec3 place;
varying vec3 own;
varying vec3 face;
varying float needles;
varying float tone;
// Shade is asked for once a corner: a tree is small beside the shade of a wall.
varying float lit;

void vertex() {
	needles = UV.x;
	float high = UV.y * 20.0;
	own = VERTEX;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = 0.5 + 0.5 * sin(TIME * 0.9 - dot(place.xz, LEAN_WAY) / 60.0);
	place.xz += LEAN_WAY * high * length(MODEL_MATRIX[1].xyz) * high * (0.024 + 0.004 * sway * gust);
	face = MODEL_NORMAL_MATRIX * NORMAL;
	tone = world_grain(floor(VERTEX.xz / 9.0));
	mat3 turn = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
	lit = sun_reaches(VERTEX + vec3(0.0, 2.0, 0.0), sun_way * turn, 7);
	POSITION = far_place(VIEW_MATRIX * vec4(place, 1.0), PROJECTION_MATRIX);
}

void fragment() {
	vec3 n = normalize(face);
	vec3 leaf = mix(vec3(0.052, 0.070, 0.026), vec3(0.115, 0.122, 0.040), tone);
	leaf *= 0.75 + 0.5 * world_patch(place.xz / 2.1 + place.y);
	vec3 base = mix(vec3(0.105, 0.078, 0.060), leaf, needles);
	// Light comes through the needles, so a crown against the sun glows at its rim.
	float wrap = clamp((dot(n, sun_way) + 0.45 * needles) / (1.0 + 0.45 * needles), 0.0, 1.0);
	vec3 light = sun_colour * sun_energy * wrap * lit + 0.8 * open_light(n);
	ALBEDO = seen_from_afar(base * light, place, CAMERA_POSITION_WORLD, TIME);
	ALBEDO = behind_bank(ALBEDO, VERTEX, INV_VIEW_MATRIX);
}
