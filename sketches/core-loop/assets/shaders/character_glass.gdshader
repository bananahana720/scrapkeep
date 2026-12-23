shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

// Thick curved glass: clear to look through, a bright skin of sky at a flat angle, fine scratches that
// only show where the sun strikes them, and dust that has collected along the clamps.
#include "res://assets/shaders/character_surface.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 dust : source_color = vec4(0.70, 0.52, 0.36, 0.45);

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float skin = pow(1.0 - facing, 4.0);
	vec3 d = texture(detail, UV * vec2(6.0, 1.0)).rgb;
	float rim = abs(UV.y * 2.0 - 1.0);
	float dirt = smoothstep(0.70, 1.0, rim + (d.g - 0.5) * 0.5) * 0.6 + smoothstep(0.62, 0.9, d.b) * 0.10;
	ALBEDO = dust.rgb * dirt;
	ROUGHNESS = 0.03 + 0.20 * smoothstep(0.55, 0.8, d.g);
	SPECULAR = 0.75;
	METALLIC = 0.0;
	ALPHA = clamp(0.05 + 0.60 * skin + dirt * dust.a, 0.0, 0.85);
}
