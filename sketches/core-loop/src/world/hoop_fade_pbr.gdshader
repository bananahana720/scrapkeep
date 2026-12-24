shader_type spatial;
render_mode blend_mix, depth_draw_disabled, cull_back, unshaded;

// Plain, even, shine-free one-piece fade pass for takeoff hoop StandardMaterial3D surfaces.
// Always paired with hoop_fade_depth.gdshader at render_priority -1 so inner bolts and strips never bleed through.
instance uniform float hoop_alpha = 1.0;

uniform vec4 base_tint : source_color = vec4(1.0);
uniform vec3 emit_col : source_color = vec3(0.0);
uniform float emit_energy = 0.0;
uniform float rough_val = 1.0;
uniform float metal_val = 0.0;
uniform float rim_val = 0.0;
uniform float rim_tint_val = 0.0;

void fragment() {
	vec3 col = mix(COLOR.rgb * base_tint.rgb, vec3(0.20, 0.22, 0.24), 0.35);
	if (emit_energy > 0.01) {
		col = mix(col, emit_col * 0.50, 0.45);
	}
	ALBEDO = col;
	ALPHA = clamp(hoop_alpha, 0.0, 1.0);
}
