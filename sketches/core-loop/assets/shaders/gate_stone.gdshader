shader_type spatial;
// The mountain's own granite on the foot of a gatepost and on what is left of it. The grain is fixed to the stone, so it
// turns with a piece that flies. Nothing of it ever comes between the lens and the ball, so it cuts no view into itself.
#include "res://assets/park/highdraft_surface.gdshaderinc"

varying vec3 at;
varying vec3 face;

void vertex() {
	at = VERTEX * 2.0 + 40.0;
	face = NORMAL;
}

void fragment() {
	Surface rock = high_rock(at, normalize(face), 0.0, 0.0, at);
	ALBEDO = rock.albedo * 1.1;
	NORMAL = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * rock.normal);
	ROUGHNESS = rock.roughness;
	SPECULAR = 0.3;
}
