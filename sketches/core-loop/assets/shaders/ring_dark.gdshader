shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back;

// Takes the light out of the ring of a cable that takes nobody, its own glow too. It thins with the ring it lies on.
uniform float left : hint_range(0.0, 1.0) = 0.2;
instance uniform float hoop_alpha = 1.0;

void fragment() {
	ALBEDO = vec3(mix(1.0, left, clamp(hoop_alpha, 0.0, 1.0)));
}
