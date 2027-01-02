shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform vec4 wake_color : source_color = vec4(0.78, 0.94, 1.0, 0.34);
uniform bool reduce_flashes = false;

void fragment() {
	float spd = reduce_flashes ? 0.4 : 2.6;
	float streak = 0.55 + 0.45 * sin((UV.y * 12.0 - TIME * spd) * 3.14159);
	float edge = clamp(1.0 - abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	float fresnel = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.2);
	ALBEDO = wake_color.rgb * (0.95 + 0.35 * streak);
	ALPHA = clamp(wake_color.a * (0.45 + 0.55 * streak) * (0.35 + 0.65 * edge + fresnel * 0.25), 0.0, 0.85);
}
