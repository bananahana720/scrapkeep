shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec3 tint : source_color;
uniform float opacity;
uniform float travel;
varying vec2 radial;
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	radial = VERTEX.xz;
	VERTEX.y *= 0.48;
}
void fragment() {
	float arc = fract(atan(radial.y, radial.x) * 3.0 / TAU - travel);
	float tail = smoothstep(0.04, 0.76, arc) * (1.0 - smoothstep(0.79, 0.83, arc));
	ALBEDO = mix(tint, vec3(1.0, 0.84, 0.55), 0.55 * smoothstep(0.68, 0.8, arc));
	ALPHA = opacity * tail * 0.65 * friendly_coverage(VERTEX, horde_ball_view);
}
