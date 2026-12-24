shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// The thread of steam over the kettle: one upright card that turns to the lens, thin at its foot, torn at its head.
#include "res://assets/shaders/world_surface.gdshaderinc"
uniform vec3 tint : source_color = vec3(0.86, 0.72, 0.64);
uniform float thick = 0.42;
// How many metres the wind carries its head aside.
uniform float blown_m = 0.55;
// How finely it curls and tears.
uniform float curls = 1.0;

void vertex() {
	vec2 to = normalize(CAMERA_POSITION_WORLD.xz - MODEL_MATRIX[3].xz + vec2(1e-4, 0.0));
	float up = UV.y;
	vec3 world = MODEL_MATRIX[3].xyz + vec3(to.y, 0.0, -to.x) * VERTEX.x + vec3(0.0, VERTEX.y, 0.0);
	// Leans with the evening wind as it climbs.
	float high = 1.0 - up;
	world.xz += vec2(0.82, 0.57) * high * high * blown_m * (1.0 + 0.33 * sin(TIME * 0.9));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	float high = 1.0 - UV.y;
	float x = UV.x * 2.0 - 1.0;
	x += (world_patch(vec2(high * 2.3 * curls - TIME * 0.75, 1.7)) - 0.5) * 1.1 * high;
	float width = mix(0.10, 0.62, high);
	float body = smoothstep(width, 0.0, abs(x));
	float torn = world_patch(vec2(x * 2.6 + 9.0, high * 4.6 * curls - TIME * 1.15)) * 0.65 + world_patch(vec2(x * 6.0, high * 9.0 * curls - TIME * 1.7)) * 0.35;
	ALBEDO = tint * mix(0.75, 0.38, high);
	ALPHA = thick * body * smoothstep(0.18, 0.70, torn) * smoothstep(0.0, 0.06, high) * smoothstep(1.0, 0.45, high);
}
