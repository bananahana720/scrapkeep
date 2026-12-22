shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;

// The lit glass seen from far away: a hard bright disc in a dark hood ring, never smaller than
// `least_px` on the screen. Close by it is smaller than the glass it sits in.
uniform float least_px = 10.0;
uniform vec3 light : source_color = vec3(1.0, 0.75, 0.44);
uniform vec3 hood : source_color = vec3(0.09, 0.11, 0.12);
instance uniform float lit = 1.0;

void vertex() {
	vec4 mid = VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float metres = least_px * 2.0 * -mid.z / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	// Nearer than this the lantern itself is bigger.
	metres *= step(0.45, metres);
	mid.xyz += normalize(-mid.xyz) * min(1.5, -mid.z * 0.2);
	mid.xy += (UV - 0.5) * vec2(2.0, -2.0) * metres * 1.5;
	POSITION = PROJECTION_MATRIX * mid;
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float edge = fwidth(r);
	float disc = 1.0 - smoothstep(0.66 - edge, 0.66 + edge, r);
	ALBEDO = mix(hood, light * mix(0.3, 1.1, lit), disc);
	ALPHA = 1.0 - smoothstep(1.0 - edge * 2.0, 1.0, r);
}
