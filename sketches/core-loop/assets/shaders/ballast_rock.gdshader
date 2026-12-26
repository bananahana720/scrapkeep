shader_type spatial;
// The mountain's own granite on a stone that turns as it falls: the grain is fixed to the stone and not to the world.
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

#include "res://assets/shaders/loose_fade.gdshaderinc"

varying vec3 at;
varying vec3 face;

void vertex() {
	at = VERTEX * 2.0 + 40.0;
	face = NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS) {
		if (lens_cut(VERTEX, FRAGCOORD.xy) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
			discard;
		}
	}
	Surface rock = high_rock(at, normalize(face), 0.0, 0.0, at);
	ALBEDO = rock.albedo * 1.1;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * rock.normal);
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
