shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

// A slow cream pulse on the ring of a cable that runs, to be read from the far side of a bowl.
uniform vec4 light : source_color;
uniform float strength = 1.6;
uniform float seconds = 2.4;
// Reduced motion: the ring just stays lit.
uniform float beat : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float swell = 0.5 - 0.5 * cos(TAU * TIME / seconds);
	float far = smoothstep(20.0, 120.0, length(VERTEX));
	ALBEDO = light.rgb * strength * mix(0.6, 0.12 + 0.88 * swell, beat) * mix(0.35, 1.0, far);
}
