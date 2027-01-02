shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec3 ink_colour : source_color = vec3(0.08, 0.09, 0.11);
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float alpha = 1.0;
instance uniform float heat = 0.0;
instance uniform float progress = 0.0;
varying vec3 glyph_view;

void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	glyph_view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float edge = smoothstep(0.0, 0.22, UV.x) * (1.0 - smoothstep(0.78, 1.0, UV.x));
	float tip = smoothstep(0.45, 0.96, UV.y);
	float ink = 1.0 - edge;
	float lens_fade = smoothstep(3.4, 7.2, -glyph_view.z);
	vec3 col = mix(tint.rgb * 1.15, vec3(1.52, 1.48, 1.36), tip * 0.65 + heat * 0.35);
	col = mix(col, ink_colour, ink * 0.72);
	float fade = 1.0 - smoothstep(0.35, 1.0, progress);
	ALBEDO = col;
	ALPHA = clamp(alpha * fade * lens_fade * 0.85 * horde_coverage(glyph_view, horde_ball_view), 0.0, 0.85);
}
