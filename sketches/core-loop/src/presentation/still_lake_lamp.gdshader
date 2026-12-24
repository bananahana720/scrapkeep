shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;

// A lamp on a string: it turns about the hook it hangs by. COLOR.a 1 is the glass, the rest is cage and hook.
#include "res://assets/shaders/still_lake.gdshaderinc"

uniform float burn = 3.4;
varying float lit;
varying vec3 flame;

void vertex() {
	vec3 hook = MODEL_MATRIX[3].xyz;
	vec2 lean = lamp_swing(hook.xz, INSTANCE_CUSTOM.x);
	float tall = -VERTEX.y;
	mat3 turn = mat3(MODEL_MATRIX);
	vec3 push = transpose(turn) * vec3(sin(lean.x), 0.0, sin(lean.y)) / length(turn[0]);
	VERTEX.xz += push.xz * tall;
	VERTEX.y += (1.0 - cos(length(lean))) * tall;
	lit = COLOR.a * INSTANCE_CUSTOM.y;
	flame = mix(vec3(1.0, 0.30, 0.06), vec3(1.0, 0.55, 0.22), INSTANCE_CUSTOM.z);
}

void fragment() {
	ALBEDO = mix(COLOR.rgb, vec3(0.03), COLOR.a);
	ROUGHNESS = 0.7;
	float core = pow(clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 1.5);
	EMISSION = flame * lit * burn * mix(0.35, 1.0, core) + ALBEDO * 0.02;
}
