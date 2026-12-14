shader_type spatial;
render_mode unshaded, fog_disabled;

// High mesas stand above the dust that fills the quarry, even across a kilometre of haze.
varying float altitude;

void vertex() {
	altitude = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 n = mat3(INV_VIEW_MATRIX) * NORMAL;
	float sun = max(0.0, dot(n, vec3(-.30, .88, .36)));
	float veil = .31 + .29 * smoothstep(400.0, 2250.0, length(VERTEX));
	veil += .20 * (1.0 - smoothstep(-80.0, 230.0, altitude));
	vec3 ridge = COLOR.rgb * (.13 + .73 * sun) + vec3(.037, .043, .06);
	ALBEDO = mix(ridge, vec3(.235, .20, .167), veil);
}
