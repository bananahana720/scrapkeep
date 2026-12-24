shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// A thin, slow breath of steam standing along a lift's rim. UV.x runs round the rim, UV.y from foot to top.
uniform vec4 tint : source_color = vec4(0.90, 0.96, 0.94, 1.0);
uniform float alpha = 0.0;
uniform float climb = 0.0;

void fragment() {
	// Sines of unlike pitch, so that the wisps do not stand in a row; whole turns of UV.x, so that the rim has no seam.
	float x = UV.x * 6.2831853;
	float wisp = 0.5 + 0.3 * sin(x * 11.0 + sin(x * 5.0) * 2.0 + UV.y * 4.0 - climb * 4.0) + 0.2 * sin(x * 29.0 - sin(x * 3.0) * 3.0 - UV.y * 7.0 + climb * 6.0);
	ALBEDO = tint.rgb;
	ALPHA = alpha * smoothstep(0.25, 0.95, wisp) * smoothstep(0.0, 0.15, UV.y) * (1.0 - smoothstep(0.3, 1.0, UV.y));
}
