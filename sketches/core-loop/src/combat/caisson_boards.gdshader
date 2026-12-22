shader_type spatial;
render_mode cull_disabled;

uniform sampler2D bank : filter_linear, repeat_disable;

void vertex() {
	vec3 arm = mat3(MODEL_MATRIX) * VERTEX;
	vec2 uv = (arm.xz / 2.0 + 20.5) / 41.0;
	float height = textureLod(bank, uv, 0.0).r;
	float rise = height - MODEL_MATRIX[3].y;
	if (rise > 0.0) {
		vec2 step_uv = vec2(1.0 / 41.0, 0.0);
		vec2 slope = vec2(
			textureLod(bank, uv + step_uv.xy, 0.0).r - textureLod(bank, uv - step_uv.xy, 0.0).r,
			textureLod(bank, uv + step_uv.yx, 0.0).r - textureLod(bank, uv - step_uv.yx, 0.0).r
		) / 4.0;
		vec3 local = transpose(mat3(MODEL_MATRIX)) * vec3(slope.x, 0.0, slope.y);
		NORMAL = normalize(NORMAL - NORMAL.y * local);
	}
	VERTEX.y += max(0.0, rise) + 0.06;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.84;
}
