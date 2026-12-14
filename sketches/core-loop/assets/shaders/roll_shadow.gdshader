shader_type spatial;
render_mode unshaded, cull_front, blend_mix, depth_draw_never, depth_test_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
instance uniform float opacity;
varying flat vec3 centre;
varying flat vec3 up;
varying flat float inverse_radius_sq;

void vertex() {
	centre = MODELVIEW_MATRIX[3].xyz;
	up = MODELVIEW_MATRIX[1].xyz;
	vec3 radius = MODELVIEW_MATRIX[0].xyz;
	inverse_radius_sq = 1.0 / dot(radius, radius);
}

void fragment() {
	// Shade the visible ground in the contact box, including ridges between triangles.
	float z = texture(scene_depth, SCREEN_UV).r;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 gap = hit.xyz / max(0.00001, hit.w) - centre;
	float height = dot(gap, up);
	float r2 = (dot(gap, gap) - height * height) * inverse_radius_sq;
	ALBEDO = vec3(0.012, 0.006, 0.004);
	ALPHA = opacity * (1.0 - smoothstep(0.06, 0.95, r2)) * (1.0 - smoothstep(0.06, 0.30, abs(height)));
}
