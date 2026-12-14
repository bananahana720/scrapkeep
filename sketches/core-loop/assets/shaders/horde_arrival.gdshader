shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"

uniform bool is_crown = false;

void vertex() {
	// All gates share one mesh. UV.x selects a tool silhouette, UV.y the
	// double band on elite arrivals. Fold unused faces down to a point.
	if (!is_crown && ((UV.x > 0.5 && abs(UV.x - INSTANCE_CUSTOM.x) > 0.25) ||
			(UV.y > 0.5 && INSTANCE_CUSTOM.y < 0.5))) {
		VERTEX = vec3(0.0);
	} else if (!is_crown && (UV.x > 0.5 || UV.y > 0.5)) {
		// A small lip keeps the applied badge off the steel from either side.
		VERTEX.z += sign(MODELVIEW_MATRIX[2].z) * 0.012;
	}
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}

void fragment() {
	if (horde_coverage(VERTEX, horde_ball_view) < 0.25) {
		discard;
	}
	ALBEDO = COLOR.rgb;
}
