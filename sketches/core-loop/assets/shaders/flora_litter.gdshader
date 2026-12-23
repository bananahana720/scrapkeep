// The shade and the dropped needles at a plant's foot, laid over the ground.
shader_type spatial;
render_mode blend_mix, depth_draw_never;

#include "res://assets/shaders/painted.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	vec4 paint = paint_in_range(COLOR);
	float out_from_foot = paint.r;
	float shade = (1.0 - smoothstep(0.05, 0.85, out_from_foot)) * 0.5 * paint.a;
	float litter = tex.a * (1.0 - smoothstep(0.2, 0.95, out_from_foot)) * 0.82;
	float cover = litter + shade * (1.0 - litter);
	ALBEDO = tex.rgb * vec3(0.95, 0.68, 0.48) * litter / max(cover, 0.001) + vec3(0.02, 0.012, 0.008) * shade * (1.0 - litter) / max(cover, 0.001);
	ALPHA = cover;
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
}
