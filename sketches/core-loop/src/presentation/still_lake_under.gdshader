shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_add;
stencil_mode read, compare_equal, 1;

// The other way to mirror the lamps: the same lamps drawn a second time, upside down, where the water is seen.
#include "res://assets/shaders/still_lake.gdshaderinc"

uniform float level = 0.0;
uniform float burn = 7.0;
varying float lit;
varying vec3 flame;

void vertex() {
	vec3 hook = MODEL_MATRIX[3].xyz;
	vec2 lean = lamp_swing(hook.xz, INSTANCE_CUSTOM.x);
	float tall = -VERTEX.y;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX + vec3(sin(lean.x) * tall, 0.0, sin(lean.y) * tall), 1.0)).xyz;
	vec3 centre = hook;
	centre.y = 2.0 * level - hook.y + 0.3;
	at.y = 2.0 * level - at.y;
	vec3 eye = CAMERA_POSITION_WORLD;
	float share = (eye.y - level) / max(eye.y - centre.y, 0.01);
	vec2 hit = mix(eye, centre, share).xz;
	vec3 stir = lake_stir(hit, 0.05);
	float past = distance(eye, centre) * (1.0 - share);
	at.xz -= 2.0 * stir.xy * past;
	vec3 sight = normalize(centre - eye);
	at += sight.y * vec3(0.0, 1.0, 0.0) * dot(stir.xy, sight.xz) * past;
	lit = COLOR.a * INSTANCE_CUSTOM.y * (0.05 + 0.95 * pow(1.0 - clamp(-sight.y, 0.0, 1.0), 4.0));
	flame = mix(vec3(1.0, 0.42, 0.12), vec3(1.0, 0.68, 0.36), INSTANCE_CUSTOM.z);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	ALBEDO = flame * lit * burn;
}
