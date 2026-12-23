shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://assets/shaders/far_depth.gdshaderinc"

uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform vec4 shade : source_color;
uniform vec4 light_side : source_color;
uniform vec4 foot : source_color;
uniform vec3 to_sun;
uniform vec3 wind;
uniform vec3 rise;
uniform float width;
// Where it starts beside the axis, how wide, how much closer the billows follow each other there, and how high it is in full view.
uniform vec3 tip = vec3(0.0);
uniform float neck = 14.0;
uniform float crowd = 1.0;
uniform float shown = 0.05;
uniform float surge;
uniform float heat;
uniform float travel;
uniform float pressure;
uniform float release;
uniform float lightning;
uniform float strength = 1.0;
uniform float motion = 1.0;

varying vec2 offset;
varying vec3 light_dir;
varying float opacity;
varying float warmth;
varying float charged;
varying float steam;

void vertex() {
	// Each quad rides the same bent centreline. Face the whole eye, including from below.
	float h = pow(fract(VERTEX.y + travel), crowd);
	float seed = UV2.x;
	float growth = sqrt(h);
	float spread = (neck + growth * 51.0) * width * (1.0 + pressure * surge);
	vec3 centre = rise * h + wind * h * h + tip * (1.0 - h);
	centre.xz += vec2(sin(h * 14.0 + seed), cos(h * 11.0 - seed)) * spread * 0.34;
	centre += (wind * (0.38 + 0.36 * h) + vec3(0.0, 72.0, 0.0)) * motion * release;
	float radius = spread * (0.74 + 0.43 * UV2.y);
	vec4 eye = MODELVIEW_MATRIX * vec4(centre, 1.0);
	eye.xy += VERTEX.xz * 2.0 * radius * length(MODEL_MATRIX[0].xyz);
	// True depth, so the land behind it stays behind it.
	POSITION = far_place(eye, PROJECTION_MATRIX);
	light_dir = mat3(VIEW_MATRIX) * to_sun;
	offset = vec2(seed + sin(h * 6.0 + seed) * 0.09, UV2.y - h * 0.43);
	warmth = 1.0 - smoothstep(0.02, mix(0.26, 0.105 + 0.05 * pressure, heat), h);
	steam = smoothstep(h, h + 0.14, release * 2.7);
	charged = smoothstep(0.18, 0.5, h) * (1.0 - smoothstep(0.5, 0.85, h));
	opacity = smoothstep(0.0, shown, h) * (1.0 - smoothstep(0.47, 1.0, h));
	opacity *= smoothstep(release * 0.75 - 0.12, release * 0.75 + 0.08, h);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec2 uv = UV * 0.41 + offset;
	float mass = texture(erosion, uv).r;
	float curl = texture(erosion, uv * 2.43 - offset * 1.6).r;
	float edge = length(p) + (mass - 0.5) * 0.34 + (curl - 0.5) * 0.17;
	float body = 1.0 - smoothstep(0.35, 0.97, edge);
	vec3 normal = normalize(vec3(p + vec2(mass, curl) * 0.36 - 0.18, max(0.1, 1.0 - dot(p, p))));
	float lighting = smoothstep(-0.58, 0.84, dot(normal, light_dir) + (0.5 - mass) * 0.46);
	vec3 smoke = mix(shade.rgb, light_side.rgb, lighting);
	float glow = mix(0.65 + 0.5 * lighting, 1.6 + 3.0 * pressure, heat);
	smoke = mix(smoke, foot.rgb * glow, warmth * mix(1.0, body * body, heat));
	smoke += vec3(0.48, 0.74, 1.0) * lightning * body * charged;
	ALBEDO = mix(smoke, mix(vec3(0.53, 0.62, 0.7), vec3(1.3, 1.34, 1.4), lighting), steam);
	ALPHA = body * opacity * strength * (0.79 + 0.19 * pressure) * (1.0 - smoothstep(0.25, 1.0, release));
}
