shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 core : source_color = vec4(1.0);
uniform vec4 rim : source_color = vec4(1.0);
varying float v_glow;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0),
		vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	v_glow = INSTANCE_CUSTOM.r;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	// A four-point star, |x|^0.5 + |y|^0.5 = 1, negative inside; over its screen gradient it is pixels.
	float f = sqrt(abs(p.x)) + sqrt(abs(p.y)) - 1.0;
	float px = f / max(fwidth(f), 0.00001);
	if (px > 0.0) {
		discard;
	}
	float edge = smoothstep(-2.0, -1.0, px);
	ALBEDO = mix(core.rgb * (1.4 - 0.6 * length(p)), rim.rgb, edge) * v_glow;
}
