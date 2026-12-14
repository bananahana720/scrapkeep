shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 heat; // pressure, release, hazard age, flash limit
varying vec3 fire;

void vertex() {
	if (COLOR.b > 0.0) {
		float travel = COLOR.g;
		float flame = 0.86 + 0.14 * sin(19.0 * heat.z + 41.0 * COLOR.b);
		VERTEX.y -= (1.0 - flame * heat.y) * travel * 1.72;
		fire = mix(vec3(2.2, 1.12, 0.35), vec3(0.20, 0.024, 0.0), travel) * heat.y;
	} else {
		float hot = smoothstep(COLOR.r, COLOR.r + 0.25, heat.x);
		fire = mix(vec3(1.4, 0.17, 0.02), vec3(3.3, 1.54, 0.29), hot * hot) * hot;
	}
	fire *= heat.w;
}

void fragment() {
	ALBEDO = fire;
}
