shader_type spatial;
render_mode cull_back;

// Rock that stands behind a picture: the world's own, held back so the people stay the bright thing.
// Its fine facets are eased, which noon light otherwise turns to crumpled paper at this distance, and
// its beds are told apart by their shade.

#include "res://assets/shaders/world_surface.gdshaderinc"

uniform vec3 tint : source_color = vec3(1.0);
// How far the scanned normal is pulled back to the face the mesh already has.
uniform float ease = 0.55;
uniform float bed_m = 4.3;

varying vec3 at;
varying vec3 face;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 lie = normalize(face);
	Surface rock = world_rock(at, lie, 0.6, 0.0);
	float bed = (at.y + 1.8 * (world_patch(at.xz / 29.0) - 0.5)) / bed_m;
	float shade = 0.72 + 0.5 * world_patch(vec2(floor(bed) * 0.61, 3.1));
	// The ledge above throws a line along the top of the bed under it.
	float under = smoothstep(0.82, 0.97, fract(bed)) * (1.0 - smoothstep(0.6, 0.9, lie.y));
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(mix(rock.normal, lie, ease)));
	vec4 paint = paint_in_range(COLOR);
	ALBEDO = rock.albedo * tint * shade * (1.0 - 0.34 * under) * mix(0.6, 1.0, paint.r);
	AO = rock.occlusion * paint.r;
	AO_LIGHT_AFFECT = 0.38;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.22;
}
