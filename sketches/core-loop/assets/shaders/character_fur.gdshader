shader_type spatial;
render_mode alpha_to_coverage, cull_back;

#include "res://assets/shaders/character_surface.gdshaderinc"

uniform sampler2D fur_colour : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D fur_flow : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform float metres_per_uv = 2.0;
uniform float strand : hint_range(0.0004, 0.01) = 0.0019;
uniform vec3 drift = vec3(0.0);
uniform vec3 lamp_at = vec3(0.0, 0.865, 0.02);
uniform vec3 lamp = vec3(0.0);

varying flat float height;
varying vec3 along;
varying vec3 lamplight;
varying float up;

void vertex() {
	height = UV2.x;
	vec4 flow = textureLod(fur_flow, UV, 0.0);
	ChrHair hair = chr_hair(flow, height, NORMAL, TANGENT, BINORMAL, drift);
	VERTEX += hair.offset;
	lamplight = chr_lamp(VERTEX, NORMAL, lamp_at, lamp);
	up = NORMAL.y;
	along = (MODELVIEW_MATRIX * vec4(hair.strand, 0.0)).xyz;
}

void fragment() {
	vec4 flow = texture(fur_flow, UV);
	vec2 hair = chr_fur(UV * metres_per_uv, height, strand);
	ALBEDO = texture(fur_colour, UV).rgb * mix(0.78, 1.26, height) * (0.87 + 0.26 * hair.y);
	ALPHA = height <= 0.0 ? 1.0 : hair.x * step(0.02, flow.b);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV;
	EMISSION = ALBEDO * lamplight * (mix(0.45, 1.0, height) + 1.6 * height * chr_edge(NORMAL, VIEW, up)) * flow.a;
	ROUGHNESS = 0.85;
	SPECULAR = 0.12;
	AO = flow.a * mix(0.42, 1.0, height);
	AO_LIGHT_AFFECT = 0.25;
}

void light() {
	float depth = mix(0.35, 1.0, height);
	DIFFUSE_LIGHT += chr_fur_diffuse(NORMAL, LIGHT, VIEW, normalize(along), depth) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += chr_fur_shine(NORMAL, LIGHT, VIEW, normalize(along), ALBEDO * 2.0, depth) * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
}
