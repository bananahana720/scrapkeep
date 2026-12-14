shader_type spatial;
render_mode cull_disabled;

global uniform float water_flow_scale;
varying vec3 plane;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = TIME * water_flow_scale * 2.2 + p.x * 0.56 + p.z * 0.33;
	VERTEX.xz += UV.y * UV.y * vec2(0.089 * sin(gust), 0.056 * cos(gust * 1.57));
	plane = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	float roll = smoothstep(0.18, 0.94, dot(normalize(plane), vec3(-0.5, 0.73, -0.45)));
	float rib = smoothstep(0.9, 1.0, abs(UV.x * 2.0 - 1.0));
	vec3 leaf = COLOR.rgb * (0.75 + 0.43 * roll) + vec3(0.095, 0.069, 0.027) * rib * UV.y;
	ALBEDO = leaf;
	EMISSION = leaf * (0.25 + 0.42 * UV.y + 0.26 * roll);
	ROUGHNESS = 0.49;
	SPECULAR = 0.31;
}
