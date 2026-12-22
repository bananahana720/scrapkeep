shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
#include "res://assets/shaders/world_surface.gdshaderinc"

// The cave's roof as the still lake shows it: the same meshes in a few plain colours, seen by the mirror's eye alone.
// Rock with its lamplight baked in carries it in UV, as in rim_vault.gdshader. Other rock has only the cave's gloom.
uniform float water_y = 0.0;
uniform vec3 stone = vec3(0.024, 0.0185, 0.0135);
uniform float baked = 0.0;
// The heights between which the wall of a hole goes from gloom to the day outside.
uniform vec2 day = vec2(1e6, 2e6);
// The lake's middle and how far round it the rock is drawn. Some of these meshes run on for a kilometre.
uniform vec4 near = vec4(0.0, 0.0, 1e6, 0.0);
// Ground that is seen more edge-on than this is left out. Its flat tops would stand in the water as rows of bright dashes.
uniform float skim = 0.0;
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Every eye but the mirror's is above the water and gets nothing to draw.
	POSITION = CAMERA_POSITION_WORLD.y < water_y ? PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	if (place.y < water_y || distance(place.xz, near.xy) > near.z) {
		discard;
	}
	if (skim > 0.0 && abs(dot(normalize(cross(dFdx(VERTEX), dFdy(VERTEX))), VIEW)) < skim) {
		discard;
	}
	float beds = world_patch(vec2(place.x - place.z, place.y * 2.6) / 7.0);
	float broad = world_patch(place.xz / 17.0);
	vec2 lamp = min(UV, vec2(1.5));
	vec3 lamps = vec3(2.6, 1.48, 0.69) * lamp.x + vec3(1.07, 0.93, 0.82) * lamp.y;
	vec3 lit = stone * (0.55 + 0.5 * beds + 0.4 * broad) * (1.0 + baked * lamps * 3.4);
	float open = smoothstep(day.x, day.y, place.y);
	lit = mix(lit, vec3(0.50, 0.45, 0.36) * mix(0.30 + 1.1 * beds, 1.0, open * open), open);
	ALBEDO = mix(lit, vec3(0.028, 0.025, 0.026), smoothstep(42.0, 443.0, length(VERTEX)) * 0.48);
}
