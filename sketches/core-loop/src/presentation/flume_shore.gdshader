shader_type spatial;
render_mode unshaded, cull_disabled;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// The red line where dry ground begins. It lies on the floor, and on the water once that has come up to it.
uniform vec3 danger_color : source_color;
uniform float fill;
uniform float top;

void vertex() {
	// UV.x: 0 where the floor is level and the water runs out thin.
	VERTEX.y = mix(VERTEX.y, max(VERTEX.y, top + 0.05), UV.x * smoothstep(0.74, 0.84, fill));
}

void fragment() {
	ALBEDO = danger_color;
	ALPHA = chase_coverage(VERTEX, VIEW_MATRIX);
}
