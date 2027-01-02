shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
varying vec4 v_col;
varying float v_len;
void vertex() {
	v_col = COLOR;
	v_len = clamp(abs(VERTEX.z) / 0.16, 0.0, 1.0);
}
void fragment() {
	float fres = pow(max(dot(normalize(NORMAL), VIEW), 0.0), 1.45);
	float tail = 1.0 - smoothstep(0.45, 1.0, v_len);
	ALBEDO = mix(v_col.rgb * 1.15, vec3(1.55, 1.65, 1.75), fres * 0.52) * (0.35 + 0.65 * fres) * (0.45 + 0.55 * tail);
	ALPHA = v_col.a * fres * tail * 0.78;
}
