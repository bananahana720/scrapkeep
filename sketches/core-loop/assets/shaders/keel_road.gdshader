shader_type spatial;
// Freshly broken granite: pale, with turf only here and there where a piece of the old top came along.
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform float pale = 1.45;

varying vec3 at;
varying vec3 face;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	float turf = smoothstep(0.66, 0.76, 0.7 * world_patch(at.xz / 11.0 + 2.3) + 0.3 * world_patch(at.xz / 2.1));
	Surface rock = high_rock(at, normalize(face), turf, 0.0, at);
	ALBEDO = rock.albedo * mix(pale, 1.0, turf);
	NORMAL = normalize(mat3(VIEW_MATRIX) * rock.normal);
	AO = rock.occlusion;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
