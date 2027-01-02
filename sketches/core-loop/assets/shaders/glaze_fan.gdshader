shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_never, skip_vertex_transform;

// A breath of fire that runs out over the ground as a fan. Every card is one flame on its way outwards; it stays upright and
// turns to the eye. INSTANCE_CUSTOM: its own moment, its place in the fan -1..1, how wide and how tall it is.
#include "res://assets/shaders/world_surface.gdshaderinc"

uniform float half_angle = 0.785;
uniform float reach_m = 60.0;
// Seconds since the mouth opened, and how long fire leaves it.
uniform float since = -1.0;
uniform float blows_s = 1.0;
uniform float speed = 115.0;
uniform float mouth_m = 3.2;
uniform vec3 low_fire = vec3(1.7, 0.82, 0.22);
// danger: it burns whoever stands in it
uniform vec3 high_fire = vec3(1.2, 0.30, 0.03);
uniform vec2 thin_m = vec2(5.0, 16.0);

varying float own;
varying float shown;

void vertex() {
	own = INSTANCE_CUSTOM.x;
	float out_m = fract(own * 7.31 + since * speed / reach_m) * reach_m;
	float left_at = since - out_m / speed;
	shown = step(0.0, left_at) * (1.0 - smoothstep(blows_s, blows_s + 0.18, left_at));
	shown *= 1.0 - smoothstep(reach_m * 0.9, reach_m, out_m);
	float turn = INSTANCE_CUSTOM.y * half_angle;
	float share = out_m / reach_m;
	vec3 way = normalize(mat3(MODEL_MATRIX) * vec3(sin(turn), 0.0, cos(turn)));
	vec3 foot_at = MODEL_MATRIX[3].xyz + way * (out_m + 1.5);
	foot_at.y += mouth_m * exp(-out_m * 0.22);
	vec3 to_eye = CAMERA_POSITION_WORLD - foot_at;
	vec3 right = normalize(vec3(to_eye.z, 0.0, -to_eye.x) + vec3(0.0001, 0.0, 0.0));
	float tall = mix(1.6, 5.2, sqrt(share)) * INSTANCE_CUSTOM.w;
	float wide = mix(1.4, 7.0, share) * INSTANCE_CUSTOM.z;
	vec3 at = foot_at + right * VERTEX.x * wide + vec3(0.0, VERTEX.y * tall, 0.0) + way * VERTEX.y * tall * 0.45;
	VERTEX = shown > 0.001 ? (VIEW_MATRIX * vec4(at, 1.0)).xyz : vec3(0.0, 0.0, 10.0);
}

void fragment() {
	float t = since * 1.6 + own * 40.0;
	float h = 1.0 - UV.y;
	float lick = world_patch(vec2(own * 53.0 + UV.x * 1.5, h * 1.6 - t * 2.4));
	float fine = world_patch(vec2(own * 17.0 + UV.x * 5.0, h * 4.0 - t * 4.2));
	float x = abs(UV.x - 0.5 + (lick - 0.5) * 0.9 * h) * 2.0;
	float body = 1.0 - x * (1.0 + 0.6 * h) - 0.62 * h - (0.75 * fine - 0.12) * (0.30 + 0.75 * h);
	float soft = max(fwidth(body), 0.04);
	float flame = smoothstep(0.0, soft, body) * smoothstep(0.0, 0.12, h + 0.12 * fine);
	ALBEDO = mix(high_fire, low_fire, smoothstep(0.12, 0.42, body - 0.18 * h));
	ALPHA = 0.85 * flame * shown * smoothstep(thin_m.x, thin_m.y, -VERTEX.z);
}
