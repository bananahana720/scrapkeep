shader_type spatial;
render_mode cull_disabled;
// The Crown's spire: the granite of its walls, but cut fresh in places. A small volume says where.
#include "res://assets/park/crown_granite.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// tools/far_spire.py writes it: red how fresh the break, green water under a ledge, blue how deep in a hollow.
uniform sampler3D marks : filter_linear, repeat_disable;

const vec3 MARKS_AT = vec3(-17.25, -2.0, -17.25);
const vec3 MARKS_M = vec3(34.5, 333.0, 34.5);
// The halves turn on these, in metres from the axis.
const vec3 PIVOT = vec3(15.0, 38.0, 0.0);
// The bowl it stands in rises by this times the square of the way out.
const float BOWL = 0.000441;

varying vec3 at;
varying vec3 rest;
varying vec3 face;
varying flat mat3 turned;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The stone keeps its grain when a half falls.
	rest = VERTEX + PIVOT * vec3(COLOR.r > 0.75 ? 1.0 : (COLOR.r > 0.25 ? -1.0 : 0.0), step(0.25, COLOR.r), 0.0);
	face = NORMAL;
	turned = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz));
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(face) * (FRONT_FACING ? 1.0 : -1.0);
	// The flat stone round the foot lies outside the volume. It broke long ago.
	float plate = step(15.0, length(rest.xz)) * step(rest.y, 3.0);
	vec3 mark = mix(texture(marks, (rest - MARKS_AT) / MARKS_M).rgb, vec3(0.2, 0.0, 0.0), plate);
	vec3 facet = world_facet(rest, n);
	vec3 dx = dFdx(rest);
	vec3 dy = dFdy(rest);
	float pixel = max(length(dx), length(dy));
	WorldScan s = crown_granite(rest, facet, mark, dx, dy, pixel);

	float up = rest.y - BOWL * dot(rest.xz, rest.xz);
	s = crown_foot(s, rest, n, facet, mark.b, up, plate, dx, dy);
	Surface rock = world_finish(s, at, n, pixel, 0.0);
	float hollow = smoothstep(0.35, 1.0, mark.b);
	ALBEDO = rock.albedo * (1.0 - 0.16 * hollow);
	NORMAL = normalize(mat3(VIEW_MATRIX) * turned * rock.normal);
	AO = rock.occlusion * (1.0 - 0.45 * hollow);
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
