shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D shock_map : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform sampler2D dust_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float cutoff = 0.10;
void fragment() {
	float ring = texture(shock_map, UV).b;
	float grit = texture(dust_map, UV * 1.4).r;
	float field = ring * (0.72 + 0.34 * grit);
	float aa = max(fwidth(field), 0.015);
	if (field < cutoff) {
		discard;
	}
	float band = field - cutoff;
	float core_t = smoothstep(0.14 - aa, 0.28 + aa, band);
	float rim_ink = 1.0 - smoothstep(0.0, max(0.10, aa * 1.4), band);
	vec3 col = mix(vec3(0.52, 0.36, 0.24), vec3(0.90, 0.72, 0.44), core_t);
	col = mix(col, vec3(0.11, 0.08, 0.06), rim_ink * 0.94);
	ALBEDO = col;
	ALPHA = clamp(smoothstep(0.0, 0.05 + aa, band) * 0.92, 0.0, 0.94);
}
