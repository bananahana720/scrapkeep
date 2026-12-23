shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;

// Dust in a beam of sun (src/presentation/sun_shafts.gd). The box is sheared: x and y span the opening, z runs from
// it along the sunlight. What one sees is how much lit dust lies on the way to whatever is behind.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D dust_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 sunlight : source_color = vec3(1.0, 0.86, 0.66);
// Light that one metre of beam sends to the eye.
instance uniform float haze = 0.006;

const int STEPS = 7;

varying vec3 eye;
varying vec3 point;

void vertex() {
	mat4 inside = inverse(MODEL_MATRIX);
	eye = (inside * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	point = VERTEX;
}

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = length(VERTEX);
	vec3 ray = (point - eye) / far;
	vec3 a = -eye / ray;
	vec3 b = (1.0 - eye) / ray;
	vec3 lo = min(a, b);
	vec3 hi = max(a, b);
	float enter = max(max(lo.x, lo.y), max(lo.z, 0.0));
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float leave = min(min(hi.x, hi.y), min(hi.z, length(behind.xyz / behind.w)));
	float through = leave - enter;
	if (through <= 0.0) {
		discard;
	}
	vec3 way = (world - CAMERA_POSITION_WORLD) / far;
	float lit = 0.0;
	for (int i = 0; i < STEPS; i++) {
		float t = enter + through * (float(i) + 0.5) / float(STEPS);
		vec3 p = eye + ray * t;
		vec3 at = CAMERA_POSITION_WORLD + way * t;
		vec2 edge = smoothstep(vec2(0.0), vec2(0.16), p.xy) * smoothstep(vec2(0.0), vec2(0.16), 1.0 - p.xy);
		// Bars and dirt cut the beam into blades that run along the light.
		float blade = texture(dust_tex, p.xy * vec2(0.83, 0.31) + 0.17 * MODEL_MATRIX[3].xz).b;
		blade = smoothstep(0.38, 0.72, blade);
		float dust = texture(dust_tex, at.xz / 19.0 + vec2(at.y / 23.0 + TIME * 0.006, TIME * 0.004)).r;
		lit += edge.x * edge.y * blade * (0.25 + 1.4 * dust) * (1.0 - 0.75 * p.z) * smoothstep(0.6, 5.0, t);
	}
	ALBEDO = sunlight;
	ALPHA = 1.0 - exp(-haze * through * lit / float(STEPS));
}
