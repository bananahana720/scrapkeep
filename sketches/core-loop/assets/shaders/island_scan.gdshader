shader_type spatial;
render_mode cull_disabled;
// Small loose parts of the Islands' fight with a scanned surface: cords, the iron eye, splinters and chips.
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Nearer than the first to the lens it is not drawn, and from the second on whole.
uniform vec2 lens = vec2(4.0, 7.0);
uniform float metal = 0.0;
uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	if (!IN_SHADOW_PASS) {
		float coverage = smoothstep(lens.x, lens.y, length(VERTEX));
		if (coverage <= fract(dot(FRAGCOORD.xy, vec2(0.75487767, 0.5698403))) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
			discard;
		}
	}
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = texture(pigment, UV).rgb;
	METALLIC = metal;
	ROUGHNESS = texture(grain, UV).r;
	SPECULAR = 0.3;
	NORMAL_MAP = texture(relief, UV).rgb;
}
