shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// The flame at a flare pipe's mouth (src/presentation/flare_stack.gd): bright and narrow at the root, torn into tongues that
// climb and die. Only its shape moves. Its light stays the same, so it never flickers.
// The mesh is a strip: VERTEX.x from -0.5 to 0.5 across, VERTEX.y from 0 to 1 up.

uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform float tall;
uniform float wide;
// Metres the tip is blown aside.
uniform vec3 lean;
// How far the tongues have climbed. Every texture runs a whole number of times over 1, so it can start again at 0.
uniform float burn;
// 1 burns, 0 is out.
uniform float fed = 1.0;

varying float up;

void vertex() {
	up = VERTEX.y;
	vec3 at = vec3(0.0, tall * up, 0.0) + lean * up * up;
	vec3 along = mat3(MODELVIEW_MATRIX) * (vec3(0.0, tall, 0.0) + lean * 2.0 * up);
	vec4 eye = MODELVIEW_MATRIX * vec4(at, 1.0);
	vec3 side = cross(along, eye.xyz);
	// Seen from right below, the strip has no side of its own.
	side = length(side) > 0.01 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	eye.xyz += side * VERTEX.x * wide * length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * eye;
}

void fragment() {
	float across = UV.x * 2.0 - 1.0;
	float broad = texture(erosion, vec2(across * 0.2 + 0.12, up * 0.22 - burn + 0.43)).r;
	float x = across - (broad - 0.55) * 0.95 * up;
	float torn = 0.62 * texture(erosion, vec2(x * 0.5 + 0.31, up * 0.34 - burn * 2.0)).r
			+ 0.38 * texture(erosion, vec2(x * 0.95 + 0.77, up * 0.6 - burn * 3.0 + 0.2)).r;
	float body = mix(0.13, 0.4, smoothstep(0.0, 0.24, up)) * (1.0 - 0.8 * smoothstep(0.28, 1.0, up));
	float fuel = 1.0 - 0.62 * x * x / (body * body) - up * 0.8 + (torn - 0.6) * mix(0.1, 1.7, smoothstep(0.04, 0.6, up));
	fuel = min(fuel, (1.0 - up) * 1.6) - (1.0 - fed) * 1.1;
	float hot = fuel + 0.3 - up * 1.25;
	vec3 fire = mix(vec3(0.92, 0.20, 0.035), vec3(1.0, 0.47, 0.06), smoothstep(0.0, 0.4, hot));
	ALBEDO = mix(fire, vec3(1.0, 0.86, 0.42), smoothstep(0.42, 0.85, hot));
	ALPHA = smoothstep(0.0, 0.12, fuel);
}
