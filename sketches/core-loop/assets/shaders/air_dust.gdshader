// Fine dust in the air. It adds light only, and only the sun's forward scatter:
// the specks show when you look toward a low sun and are not there otherwise.
shader_type spatial;
render_mode blend_add, cull_disabled, shadows_disabled, depth_draw_never, specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://assets/shaders/target_protection.gdshaderinc"

uniform vec4 base_color : source_color = vec4(0.824, 0.773, 0.647, 1.0);
uniform float effect_clock = 0.0;
uniform float strength = 0.55;
varying float life_fade;

void vertex() {
	float phase = fract(effect_clock * 0.10 + INSTANCE_CUSTOM.r);
	life_fade = sin(phase * 3.141593);
	VERTEX.x += phase * 0.45;
	VERTEX.y += sin(effect_clock * 0.5 + INSTANCE_CUSTOM.r * 6.283185) * 0.06;
}

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float shape = pow(max(1.0 - dot(point, point), 0.0), 3.0);
	float dist = length(VERTEX);
	ALBEDO = base_color.rgb;
	ALPHA = dressing_protected(SCREEN_UV) ? 0.0
			: shape * strength * life_fade * smoothstep(3.0, 7.0, dist) * (1.0 - smoothstep(20.0, 29.0, dist));
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float height = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).y;
		float low = 1.0 - smoothstep(0.2, 0.55, height);
		float toward = pow(max(dot(LIGHT, -VIEW), 0.0), 6.0);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * low * toward * 1.6;
	}
}
