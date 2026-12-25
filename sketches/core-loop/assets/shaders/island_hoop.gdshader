shader_type spatial;
#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/island_hemp.gdshaderinc"

// A hoop of the same three-strand rope that holds the mountain, laid small. hemp_hoop.gd builds it. UV is the fibres'
// own, and UV2.x counts the tarred places round the hoop.
uniform sampler2D hemp : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
// Which share of the hoop is tarred.
uniform float tarred = 0.11;

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 fibre = texture(hemp, UV).rgb;
	float off = abs(fract(UV2.x) - 0.5) + (fibre.g - 0.5) * 0.03;
	float tar = 1.0 - smoothstep(tarred * 0.5 - 0.008, tarred * 0.5 + 0.008, off);
	ALBEDO = island_hemp(fibre, tar);
	ROUGHNESS = mix(texture(grain, UV).r, 0.48, tar);
	SPECULAR = 0.3;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = 1.2;
}
