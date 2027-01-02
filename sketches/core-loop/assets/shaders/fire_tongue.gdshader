shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never, skip_vertex_transform;

// One flame, a card that turns to the eye and stays upright. INSTANCE_CUSTOM: its own moment, how wide and how tall it is.
#include "res://assets/shaders/world_surface.gdshaderinc"

uniform float high_m = 3.0;
uniform vec3 low_fire = vec3(1.9, 1.02, 0.30);
// danger: a ball that stays in the fire too long is burnt
uniform vec3 high_fire = vec3(1.0, 0.24, 0.03);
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
	float lick = world_patch(vec2(own * 53.0 + UV.x * 1.5, h * 1.6 - t * 1.7));
	float fine = world_patch(vec2(own * 17.0 + UV.x * 5.0, h * 4.0 - t * 3.2));
	// It sways more the higher it is, and thins to a point.
	float x = abs(UV.x - 0.5 + (lick - 0.5) * 0.9 * h) * 2.0;
	float body = 1.0 - x * (1.0 + 0.9 * h) - 0.62 * h - (0.75 * fine - 0.12) * (0.30 + 0.75 * h);
	// A shape with holes: a sharp edge, however far off it is.
	float soft = max(fwidth(body), 0.03);
	float flame = smoothstep(0.0, soft, body) * smoothstep(0.0, 0.10, h + 0.1 * fine);
	// Thin at the tips, then orange, and pale at the foot and in the middle.
	vec3 colour = mix(high_fire, mix(high_fire, low_fire, 0.3), smoothstep(0.07, 0.07 + soft, body - 0.10 * h));
	colour = mix(colour, low_fire, smoothstep(0.40, 0.43 + soft, body - 0.25 * h));
	ALBEDO = colour;
	ALPHA = 0.86 * flame * smoothstep(thin_m.x, thin_m.y, -VERTEX.z);
}
