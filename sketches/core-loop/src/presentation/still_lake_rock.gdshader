shader_type spatial;
render_mode unshaded, cull_back, fog_disabled;
#include "res://assets/shaders/world_surface.gdshaderinc"

// The cave's roof as the still lake shows it: the same meshes in a few plain colours, seen by the mirror's eye alone.
// UV is the lamplight baked into the rock, as in rim_vault.gdshader, or nothing where only the cave's gloom lies on it.
// UV2 holds the heights between which the wall of a hole goes from gloom to the day outside, or nothing.
uniform float water_y = 0.0;
uniform vec3 stone = vec3(0.024, 0.0185, 0.0135);
// The lake's middle and how far round it the rock is drawn. Some of these meshes run on for a kilometre.
uniform vec3 near = vec3(0.0, 0.0, 1e6);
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
	float beds = world_patch(vec2(place.x - place.z, place.y * 2.6) / 7.0);
	float broad = world_patch(place.xz / 17.0);
	vec2 lamp = min(UV, vec2(1.5));
	vec3 lamps = vec3(2.6, 1.48, 0.69) * lamp.x + vec3(1.07, 0.93, 0.82) * lamp.y;
	vec3 lit = stone * (0.55 + 0.5 * beds + 0.4 * broad) * (1.0 + lamps * 3.4);
	float open = UV2.y > UV2.x ? smoothstep(UV2.x, UV2.y, place.y) : 0.0;
	lit = mix(lit, vec3(0.50, 0.45, 0.36) * mix(0.30 + 1.1 * beds, 1.0, open * open), open);
	ALBEDO = mix(lit, vec3(0.028, 0.025, 0.026), smoothstep(42.0, 443.0, length(VERTEX)) * 0.48);
}
