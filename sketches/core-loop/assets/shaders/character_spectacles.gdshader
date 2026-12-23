shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

// Old reading glasses: the eyes show through, thumb marks and fine scratches catch the sky.
#include "res://assets/shaders/character_surface.gdshaderinc"

uniform vec3 smeared : source_color = vec3(0.78, 0.80, 0.76);

void fragment() {
	float thumb = smoothstep(0.52, 0.85, chr_noise(UV * 7.0) * 0.7 + chr_noise(UV * 26.0) * 0.3);
	float scratch = smoothstep(0.80, 0.92, chr_noise(UV * vec2(9.0, 160.0)));
	float slant = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = smeared * (0.35 + 0.65 * thumb);
	ROUGHNESS = 0.05 + 0.30 * thumb + 0.25 * scratch;
	SPECULAR = 0.8;
	ALPHA = clamp(0.07 + 0.15 * thumb + 0.10 * scratch + 0.55 * slant, 0.0, 0.8);
}
