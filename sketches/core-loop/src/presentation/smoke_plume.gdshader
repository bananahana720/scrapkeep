shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Smoke off a flame: one leaning body that starts thin and widens steadily. SmokeColumn drives it like smoke_column.gdshader
// and gives it the same mesh. Its cards share one pattern that lies on the body itself and climbs with them, so
// neighbours have the same edge and no card shows its own outline.

#include "res://assets/shaders/far_depth.gdshaderinc"

uniform sampler2D erosion : filter_linear_mipmap, repeat_enable;
uniform vec4 shade : source_color;
uniform vec4 light_side : source_color;
// What it looks like right over the flame.
uniform vec4 foot : source_color;
uniform vec3 to_sun;
uniform vec3 wind;
uniform vec3 rise;
uniform vec3 tip = vec3(0.0);
uniform float width;
uniform float neck = 1.6;
uniform float crowd = 1.6;
uniform float shown = 0.012;
uniform float surge;
uniform float travel;
uniform float pressure;
uniform float release;
uniform float strength = 1.0;
uniform float motion = 1.0;

varying vec2 card;
varying vec3 light_dir;
varying vec2 across_dir;
varying float across;
varying float height;
varying float opacity;
varying float steam;
varying float root;

void vertex() {
	float h = pow(fract(VERTEX.y + travel), crowd);
	float spread = (neck + 51.0 * pow(h, 0.8)) * width * (1.0 + pressure * surge * 0.5);
	vec3 centre = rise * h + wind * h * h + tip * (1.0 - h);
	centre += (wind * (0.38 + 0.36 * h) + vec3(0.0, 72.0, 0.0)) * motion * release;
	vec3 way = mat3(VIEW_MATRIX) * (rise + wind * 2.0 * h - tip);
	// Seen along the body there is no across. Any will do.
	across_dir = length(way.xy) > 1.0 ? normalize(vec2(way.y, -way.x)) : vec2(1.0, 0.0);
	card = VERTEX.xz * 2.0;
	vec2 off = card * spread * 1.15;
	across = dot(off, across_dir) / spread;
	height = h + dot(off, normalize(way).xy) / length(way);
	vec4 eye = MODELVIEW_MATRIX * vec4(centre, 1.0);
	eye.xy += off * length(MODEL_MATRIX[0].xyz);
	POSITION = far_place(eye, PROJECTION_MATRIX);
	light_dir = mat3(VIEW_MATRIX) * to_sun;
	steam = smoothstep(h, h + 0.14, release * 2.7);
	root = 1.0 - smoothstep(0.0, 0.05, h);
	opacity = smoothstep(0.0, shown, h) * (1.0 - smoothstep(0.47, 1.0, h));
	opacity *= smoothstep(release * 0.75 - 0.12, release * 0.75 + 0.08, h);
}

void fragment() {
	// Travel starts again at 0, so the pattern repeats a whole number of times over it.
	float climbed = pow(max(height, 0.0), 1.0 / crowd) - travel;
	float big = texture(erosion, vec2(across * 0.13 + 0.3, climbed * 2.0 + 0.1)).r;
	float mid = texture(erosion, vec2(across * 0.24 + 0.63, climbed * 4.0 + 0.4)).r;
	float small = texture(erosion, vec2(across * 0.55 + 0.1, climbed * 9.0)).r;
	float x = across + (big - 0.55) * 0.55;
	float lump = max((0.58 - mid) * 0.62 + (0.58 - small) * 0.2, -0.2);
	float body = 1.0 - smoothstep(0.32, 0.8, abs(x) - lump);
	vec3 normal = normalize(vec3(across_dir * x * 1.2 + vec2(big - 0.55, 0.58 - small) * 0.4, max(0.15, 1.0 - x * x)));
	float lighting = smoothstep(-0.58, 0.9, dot(normal, light_dir) + lump * 0.5);
	vec3 smoke = mix(mix(shade.rgb, light_side.rgb, lighting), foot.rgb, root);
	ALBEDO = mix(smoke, mix(vec3(0.53, 0.62, 0.7), vec3(1.3, 1.34, 1.4), lighting), steam);
	ALPHA = body * (1.0 - smoothstep(0.3, 1.0, length(card))) * opacity * strength * (0.5 + 0.15 * pressure)
			* (1.0 - smoothstep(0.25, 1.0, release));
}
