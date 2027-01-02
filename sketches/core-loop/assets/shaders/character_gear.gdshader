shader_type spatial;
stencil_mode write, compare_always, 128;

uniform sampler2D gear_colour : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D gear_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D gear_orm : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform float bump = 1.0;
uniform vec3 lamp_at = vec3(0.0, 0.865, 0.02);
uniform vec3 lamp = vec3(0.0);
uniform vec3 front_at = vec3(0.0, 0.77, -0.36);
uniform vec3 front = vec3(0.0);
uniform vec3 middle = vec3(0.0);
uniform float reach = 0.0;

varying vec3 lamplight;
varying float up;

#include "res://assets/shaders/character_surface.gdshaderinc"

void vertex() {
	VERTEX = chr_inside(VERTEX, MODEL_MATRIX, middle, reach);
	lamplight = chr_lamp(VERTEX, NORMAL, lamp_at, lamp) + chr_lamp(VERTEX, NORMAL, front_at, front);
	up = NORMAL.y;
}

void fragment() {
	vec3 orm = texture(gear_orm, UV).rgb;
	ALBEDO = texture(gear_colour, UV).rgb;
	NORMAL_MAP = texture(gear_normal, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.2;
	EMISSION = ALBEDO * lamplight * orm.r * (1.0 + 1.6 * chr_edge(NORMAL, VIEW, up));
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
	// Cloth and suede catch light at a flat angle, metal and polished leather do not.
	RIM = smoothstep(0.62, 0.9, orm.g) * (1.0 - orm.b) * 0.22;
	RIM_TINT = 0.6;
}
