shader_type spatial;
// The mountain's own granite on a stone that turns as it falls: the grain is fixed to the stone and not to the world.
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Nearer than this to the lens it is not drawn, and from there on whole.
const vec2 LENS_M = vec2(4.0, 7.0);

varying vec3 at;
varying vec3 face;

void vertex() {
	at = VERTEX * 2.0 + 40.0;
	face = NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS) {
		float coverage = smoothstep(LENS_M.x, LENS_M.y, length(VERTEX));
		if (coverage <= fract(dot(FRAGCOORD.xy, vec2(0.75487767, 0.5698403))) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
			discard;
		}
	}
	Surface rock = high_rock(at, normalize(face), 0.0, 0.0, at);
	ALBEDO = rock.albedo * 1.1;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * rock.normal);
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
