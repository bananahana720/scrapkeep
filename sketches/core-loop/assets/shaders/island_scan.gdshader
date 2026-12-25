shader_type spatial;
render_mode cull_disabled;
// Small loose parts of the Islands' fight with a scanned surface: cords, the iron eye, splinters and chips.
#include "res://assets/shaders/chase_clearance.gdshaderinc"

#include "res://assets/shaders/loose_fade.gdshaderinc"
uniform float metal = 0.0;
uniform sampler2D pigment : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	if (!IN_SHADOW_PASS) {
		if (lens_cut(VERTEX, FRAGCOORD.xy) || chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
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
