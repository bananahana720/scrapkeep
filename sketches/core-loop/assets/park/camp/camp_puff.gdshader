shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Steam that leaks out of the gate and dust that jumps off a broken panel (src/world/camp_breath.gd):
// soft, uneven clouds that thin out as they grow. COLOR is the cloud's own, faded by its age.
#include "res://assets/shaders/world_surface.gdshaderinc"

varying vec2 seed;

void vertex() {
	float grown = length(MODEL_MATRIX[0].xyz);
	seed = vec2(world_grain(vec2(float(INSTANCE_ID), 3.0)), world_grain(vec2(float(INSTANCE_ID), 8.0))) * 40.0;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * grown, INV_VIEW_MATRIX[1] * grown, INV_VIEW_MATRIX[2] * grown, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float swirl = world_patch(p * 1.7 + seed + TIME * 0.25) * 0.6 + world_patch(p * 3.9 + seed.yx - TIME * 0.35) * 0.4;
	float body = smoothstep(1.0, 0.15, length(p) + 0.75 * (swirl - 0.45));
	// Lit from above, so that a cloud has a top and a belly.
	ALBEDO = COLOR.rgb * mix(0.72, 1.12, smoothstep(0.7, -0.7, p.y + 0.5 * (swirl - 0.5)));
	ALPHA = COLOR.a * body * smoothstep(1.2, 4.0, -VERTEX.z) * smoothstep(1.0, 0.8, length(p));
}
