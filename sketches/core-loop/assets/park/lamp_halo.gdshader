shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled;

uniform vec3 glow_color : source_color = vec3(1.0, 0.65, 0.22);
uniform float intensity = 0.85;
uniform float sharpness = 3.2;

void fragment() {
	float d = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float f = pow(d, sharpness);
	ALBEDO = glow_color * f * intensity;
	ALPHA = f;
}
