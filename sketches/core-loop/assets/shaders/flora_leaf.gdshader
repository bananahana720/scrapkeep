// Needles, leaves, blades and twigs: cut out of the atlas, lit from both sides.
shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;

#include "res://assets/shaders/flora.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float through = 0.85;	// sun that comes through a leaf from behind
uniform vec3 tint = vec3(1.0);	// this species' correction of the shared atlas

void fragment() {
	if (plant_hidden(VERTEX, VIEW_MATRIX, FRAGCOORD.xy, IN_SHADOW_PASS)) {
		discard;
	}
	vec4 tex = texture(albedo_tex, UV);
	vec2 size = vec2(textureSize(albedo_tex, 0));
	vec2 dx = dFdx(UV * size);
	vec2 dy = dFdy(UV * size);
	// Mipmaps average thin needles away; give the cover back with distance.
	float mip = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	ALPHA = tex.a * (1.0 + mip * 0.34);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * size;
	// The mesh already bends its normals into a soft mass; keep them from both sides.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 0.55;
	vec4 paint = paint_in_range(COLOR);
	vec3 colour = tex.rgb * tint * paint.rgb * 1.25 * mix(0.68, 1.0, paint.a);
	ALBEDO = colour;
	ROUGHNESS = 0.9;
	SPECULAR = 0.08;
	BACKLIGHT = colour * through * paint.a;
	AO = paint.a;
	AO_LIGHT_AFFECT = 0.2;
}
