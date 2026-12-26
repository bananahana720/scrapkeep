shader_type spatial;
render_mode cull_disabled;
// The painted model with its dark colours lifted, so that its body has a form in the shade. Light ones stay as they are.

const float LIFT = 0.5;

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(LIFT));
	ROUGHNESS = 0.8;
}
