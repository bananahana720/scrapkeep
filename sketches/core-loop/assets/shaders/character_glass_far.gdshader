shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_front, shadows_disabled;

// The far side of the dome, seen from within: years of dust on its inside catch the sky and the cabin lamp,
// so whoever sits in front of it stands out against a pale round.
#include "res://assets/shaders/character_surface.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 haze : source_color = vec3(0.86, 0.87, 0.80);
uniform float cover : hint_range(0.0, 1.0) = 0.86;
uniform vec3 lamp_at = vec3(0.0, 0.865, 0.02);
uniform vec3 lamp = vec3(0.0);

varying vec3 lamplight;

void vertex() {
	lamplight = chr_lamp(VERTEX, -NORMAL, lamp_at, lamp);
}

void fragment() {
	vec3 d = texture(detail, UV * vec2(4.0, 1.1)).rgb;
	float wiped = smoothstep(0.35, 0.75, d.g);
	NORMAL = -NORMAL;
	ALBEDO = haze * (0.86 + 0.18 * d.b);
	EMISSION = ALBEDO * lamplight;
	ROUGHNESS = 0.55;
	SPECULAR = 0.35;
	float curve = smoothstep(0.92, 0.45, abs(dot(NORMAL, VIEW)));
	ALPHA = cover * mix(0.45, 1.0, curve) * mix(1.0, 0.82, wiped) * smoothstep(1.0, 0.80, UV.y);
}
