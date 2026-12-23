shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_front, shadows_disabled;

// The far side of the dome, seen from within: clear, with a thin pale line where the glass turns edge on.
#include "res://assets/shaders/character_surface.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 haze : source_color = vec3(0.74, 0.85, 0.86);
uniform float cover : hint_range(0.0, 1.0) = 0.50;
uniform vec3 lamp_at = vec3(0.0, 0.865, 0.02);
uniform vec3 lamp = vec3(0.0);

varying vec3 lamplight;

void vertex() {
	lamplight = chr_lamp(VERTEX, -NORMAL, lamp_at, lamp);
}

void fragment() {
	vec3 d = texture(detail, UV * vec2(4.0, 1.1)).rgb;
	NORMAL = -NORMAL;
	ALBEDO = haze * (0.86 + 0.18 * d.b);
	EMISSION = ALBEDO * lamplight;
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
	ALPHA = cover * mix(0.22, 1.0, smoothstep(0.45, 0.10, abs(dot(NORMAL, VIEW))));
}
