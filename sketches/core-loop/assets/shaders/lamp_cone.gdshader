shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;

// Zero-Light3D ray-marched volumetric lamp cone (src/presentation/volumetric_volumes.gd).
// Local space: y = 0 at the lamp socket down to y = -height_m at the floor pool; x and z span [-bottom_radius, bottom_radius].
// IGN ray-start jitter removes slice banding; Henyey-Greenstein scattering lifts forward views while keeping away views clear.

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.75, 0.44);
// Bounded by FlashGuard on the script side.
uniform float density = 0.22;
uniform float top_radius = 0.35;
uniform float bottom_radius = 5.5;
uniform float height_m = 11.0;
uniform float scatter_g = 0.62;
uniform float motion_scale = 1.0;

const int STEPS = 8;

varying vec3 eye;
varying vec3 point;

float hg_phase(float cos_theta, float g) {
	float g2 = g * g;
	float denom = max(1.0 + g2 - 2.0 * g * cos_theta, 0.06);
	float raw = (1.0 - g2) / (denom * sqrt(denom));
	float side = (1.0 - g2) / pow(1.0 + g2, 1.5);
	float norm = raw / max(side, 0.001);
	return clamp(norm / (1.0 + 0.35 * max(norm - 1.0, 0.0)), 0.35, 1.90);
}

// Smooth drifting dust waves (no cell hash corners).
float mist_wisp(vec3 q) {
	float t = TIME * motion_scale;
	float a = sin(q.x * 0.43 + q.z * 0.31 + t * 0.38);
	float b = sin(q.y * 0.37 - q.x * 0.29 + t * 0.26 + 1.4);
	return 0.78 + 0.22 * (0.5 + 0.25 * a + 0.25 * b);
}

void vertex() {
	mat4 inside = inverse(MODEL_MATRIX);
	eye = (inside * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	point = VERTEX;
}

void fragment() {
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = max(length(VERTEX), 0.0001);
	vec3 ray = (point - eye) / far;
	vec3 inv_ray = vec3(
		abs(ray.x) < 1e-6 ? 1e6 : 1.0 / ray.x,
		abs(ray.y) < 1e-6 ? 1e6 : 1.0 / ray.y,
		abs(ray.z) < 1e-6 ? 1e6 : 1.0 / ray.z
	);
	vec3 box_min = vec3(-bottom_radius, -height_m, -bottom_radius);
	vec3 box_max = vec3(bottom_radius, 0.0, bottom_radius);
	vec3 a = (box_min - eye) * inv_ray;
	vec3 b = (box_max - eye) * inv_ray;
	vec3 lo = min(a, b);
	vec3 hi = max(a, b);
	float enter = max(max(lo.x, lo.y), max(lo.z, 0.0));
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float scene_dist = length(behind.xyz) / max(abs(behind.w), 0.00001);
	float leave = min(min(hi.x, hi.y), min(hi.z, scene_dist));
	float through = leave - enter;
	if (through <= 0.0) {
		discard;
	}
	float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 view_dir = normalize(world_pos - CAMERA_POSITION_WORLD);
	vec3 beam_dir = normalize(-MODEL_MATRIX[1].xyz);
	float phase = hg_phase(dot(beam_dir, -view_dir), scatter_g);
	float acc = 0.0;
	for (int i = 0; i < STEPS; i++) {
		float t = enter + through * (float(i) + ign) / float(STEPS);
		vec3 p = eye + ray * t;
		float frac = clamp(-p.y / max(height_m, 0.01), 0.0, 1.0);
		float r_at = mix(top_radius, bottom_radius, frac);
		float rad = length(p.xz) / max(r_at, 0.01);
		float core = max(0.0, 1.0 - rad * rad);
		core *= core;
		float axial = smoothstep(0.0, 0.08, frac) * (1.0 - smoothstep(0.55, 1.0, frac)) / (1.0 + 1.8 * frac * frac);
		float near_fade = smoothstep(1.2, 5.5, t);
		float depth_fade = smoothstep(0.0, 1.4, scene_dist - t);
		acc += core * axial * near_fade * depth_fade * mist_wisp(p);
	}
	float optical = acc / float(STEPS) * (through / max(bottom_radius * 1.4, 1.0));
	ALBEDO = lamp_color;
	ALPHA = clamp(1.0 - exp(-optical * density * phase), 0.0, 0.42);
}
