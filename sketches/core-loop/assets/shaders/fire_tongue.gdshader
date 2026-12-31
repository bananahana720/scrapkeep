shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never, skip_vertex_transform;

// One flame, a card that turns to the eye and stays upright. INSTANCE_CUSTOM: its own moment, how wide and how tall it is.
#include "res://assets/shaders/world_surface.gdshaderinc"

uniform float high_m = 3.0;
uniform vec3 low_fire = vec3(1.7, 0.78, 0.2);
// danger: a ball that stays in the fire too long is burnt
uniform vec3 high_fire = vec3(1.0, 0.2, 0.03);
uniform float motion = 1.0;
// Thin so close to the eye that it never stands before the ball.
uniform vec2 thin_m = vec2(5.0, 16.0);

varying float own;

void vertex() {
	own = INSTANCE_CUSTOM.x;
	vec3 foot_at = MODEL_MATRIX[3].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - foot_at;
	vec3 right = normalize(vec3(to_eye.z, 0.0, -to_eye.x) + vec3(0.0001, 0.0, 0.0));
	float swell = 0.75 + 0.5 * world_patch(vec2(own * 91.0, TIME * motion * 0.8));
	vec3 at = foot_at + right * VERTEX.x * high_m * 0.8 * INSTANCE_CUSTOM.y + vec3(0.0, VERTEX.y * high_m * INSTANCE_CUSTOM.z * swell, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

void fragment() {
	float t = TIME * motion + own * 40.0;
	float h = 1.0 - UV.y;
	float lick = world_patch(vec2(own * 53.0 + UV.x * 1.5, h * 2.0 - t * 1.9));
	float fine = world_patch(vec2(own * 17.0 + UV.x * 4.5, h * 4.5 - t * 3.6));
	float x = abs(UV.x - 0.5 + (lick - 0.5) * 0.7 * h) * 2.0;
	float body = 1.0 - x - 0.75 * h * h - (0.55 * fine + 0.25 * lick) * (0.35 + h);
	float flame = smoothstep(0.02, 0.4, body) * smoothstep(0.0, 0.2, h);
	ALBEDO = mix(high_fire, low_fire, smoothstep(0.1, 0.75, body));
	ALPHA = 0.8 * flame * smoothstep(thin_m.x, thin_m.y, -VERTEX.z);
}
