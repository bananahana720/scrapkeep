shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

#include "res://src/world/tube_window.gdshaderinc"

// The panes of a water tube's windows, on the bore itself so a ball rolls over them.
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at;
	float edge = window_edge(world, at);
	if (edge >= 1.0 || window_bar(at)) {
		discard;
	}
	float slant = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALBEDO = vec3(0.50, 0.66, 0.68);
	ROUGHNESS = 0.08;
	ALPHA = 0.06 + 0.22 * slant + 0.25 * smoothstep(0.85, 1.0, edge);
}
