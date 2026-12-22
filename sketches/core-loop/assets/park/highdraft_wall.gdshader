shader_type spatial;
render_mode cull_disabled;
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

varying vec3 at;
varying vec3 face;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(face) * (FRONT_FACING ? 1.0 : -1.0);
	Surface rock = high_rock(at, n, 0.8, 0.0, at);
	ALBEDO = rock.albedo;
	NORMAL = normalize(mat3(VIEW_MATRIX) * rock.normal);
	AO = rock.occlusion;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
