shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha = 1.0;
uniform float pull = 1.2;
varying vec3 glow_view;

void vertex() {
	vec3 centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	// Drawn toward the eye along its own ray, same size on screen, so the plate it lies on does not cut it.
	float near = 1.0 - min(0.5, pull / max(0.01, -centre.z));
	glow_view = (centre + vec3(VERTEX.xy * length(MODEL_MATRIX[0].xyz), 0.0)) * near;
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(glow_view, 1.0);
}

void fragment() {
	float soft = 1.0 - smoothstep(0.0, 1.0, length(UV * 2.0 - 1.0));
	ALBEDO = tint.rgb;
	ALPHA = alpha * soft * soft * horde_coverage(glow_view, horde_ball_view);
}
