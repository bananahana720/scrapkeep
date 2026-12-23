// Trunks, limbs and dead wood.
shader_type spatial;

#include "res://assets/shaders/flora.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 shade = vec3(1.0);		// for another light than the one it was matched to

void fragment() {
	if (plant_hidden(VERTEX, VIEW_MATRIX, FRAGCOORD.xy, IN_SHADOW_PASS)) {
		discard;
	}
	// Bark seen from far off is one dark grey: its furrows are thinner than a pixel there, and would sparkle.
	vec2 grain = fwidth(UV * vec2(textureSize(albedo_tex, 0)));
	float fine = 1.0 - smoothstep(1.5, 6.0, max(grain.x, grain.y));
	vec4 paint = paint_in_range(COLOR);
	vec3 colour = texture(albedo_tex, UV, 1.5 - fine).rgb * paint.rgb * 1.25 * shade;
	ALBEDO = colour * mix(0.5, 1.0, paint.a);
	NORMAL_MAP = texture(normal_tex, UV, 1.5 - fine).rgb;
	NORMAL_MAP_DEPTH = 1.3 * fine;
	ROUGHNESS = 0.93;
	SPECULAR = 0.15;
	AO = paint.a;
	AO_LIGHT_AFFECT = 0.5;
}
