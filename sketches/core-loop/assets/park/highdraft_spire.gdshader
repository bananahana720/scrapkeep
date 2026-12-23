shader_type spatial;
render_mode cull_disabled;
// The halves of the Crown's spire in the last fight, in the same granite as the spire that stood there.
#include "res://assets/park/crown_granite.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Where the ground reached while the stone still stood, from the middle of the half.
const float GROUND = -19.0;

varying vec3 at;
varying vec3 rest;
varying vec3 face;
varying vec3 mark;
varying flat mat3 turned;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// In metres as the half stands there, but turned with it: the stone keeps its grain when it falls.
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	rest = VERTEX * size;
	face = NORMAL / size;
	turned = mat3(MODEL_MATRIX[0].xyz / size.x, MODEL_MATRIX[1].xyz / size.y, MODEL_MATRIX[2].xyz / size.z);
	// tools/far_spire_halves.py writes it, see crown_granite.gdshaderinc.
	mark = COLOR.rgb;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(face) * (FRONT_FACING ? 1.0 : -1.0);
	vec3 dx = dFdx(rest);
	vec3 dy = dFdy(rest);
	float pixel = max(length(dx), length(dy));
	vec3 facet = world_facet(rest, n);
	// Both long sides would show the same stain at the same spot.
	vec3 seat = rest + (facet.x < -0.7 ? vec3(0.0, 13.0, 6.0) : vec3(0.0));
	WorldScan s = crown_granite(seat, facet, mark, dx, dy, pixel);
	s = crown_foot(s, rest, n, facet, mark.b, rest.y - GROUND, 0.0, dx, dy);
	Surface rock = world_finish(s, at, n, pixel, 0.0);
	float hollow = smoothstep(0.35, 1.0, mark.b);
	ALBEDO = rock.albedo * (1.0 - 0.16 * hollow);
	NORMAL = normalize(mat3(VIEW_MATRIX) * turned * rock.normal);
	AO = rock.occlusion * (1.0 - 0.45 * hollow);
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
