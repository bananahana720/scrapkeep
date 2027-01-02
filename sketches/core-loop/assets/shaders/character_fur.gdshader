shader_type spatial;
render_mode alpha_to_coverage, cull_back;
stencil_mode write, compare_always, 128;

#include "res://assets/shaders/character_surface.gdshaderinc"

uniform sampler2D fur_colour : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D fur_flow : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform float metres_per_uv = 2.0;
uniform float strand : hint_range(0.0004, 0.01) = 0.0019;
uniform vec3 drift = vec3(0.0);
uniform vec3 lamp_at = vec3(0.0, 0.865, 0.02);
uniform vec3 lamp = vec3(0.0);
uniform vec3 front_at = vec3(0.0, 0.77, -0.36);
uniform vec3 front = vec3(0.0);
uniform vec3 middle = vec3(0.0);
uniform float reach = 0.0;

varying flat float height;
varying vec3 along;
varying vec3 lamplight;
varying float up;

void vertex() {
	height = UV2.x;
	vec4 flow = textureLod(fur_flow, UV, 0.0);
	ChrHair hair = chr_hair(flow, height, NORMAL, TANGENT, BINORMAL, drift);
	VERTEX += hair.offset;
	VERTEX = chr_inside(VERTEX, MODEL_MATRIX, middle, reach);
	lamplight = chr_lamp(VERTEX, NORMAL, lamp_at, lamp) + chr_lamp(VERTEX, NORMAL, front_at, front);
	up = NORMAL.y;
	along = (MODELVIEW_MATRIX * vec4(hair.strand, 0.0)).xyz;
}

void fragment() {
	vec4 flow = texture(fur_flow, UV);
	vec2 hair = chr_fur(UV * metres_per_uv, height, strand);
	// Far away the hairs are finer than a pixel: their light and dark melts into one clear colour.
	float far = smoothstep(0.7, 3.0, length(fwidth(UV * metres_per_uv)) / strand);
	// So does short hair: a face is one clean shape.
	far = max(far, smoothstep(0.32, 0.10, flow.b));
	ALBEDO = texture(fur_colour, UV).rgb * mix(mix(0.78, 1.26, height) * (0.87 + 0.26 * hair.y), 1.10, far);
	ALPHA = height <= 0.0 ? 1.0 : hair.x * step(0.02, flow.b);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV;
	EMISSION = ALBEDO * lamplight * (mix(mix(0.45, 1.0, height), 1.0, far) + 1.6 * height * chr_edge(NORMAL, VIEW, up)) * flow.a;
	ROUGHNESS = 0.85;
	SPECULAR = 0.12;
	AO = flow.a * mix(mix(0.42, 1.0, height), 1.0, far);
	AO_LIGHT_AFFECT = 0.25;
}

void light() {
	float depth = mix(0.35, 1.0, height);
	DIFFUSE_LIGHT += chr_fur_diffuse(NORMAL, LIGHT, VIEW, normalize(along), depth) * ATTENUATION * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += chr_fur_shine(NORMAL, LIGHT, VIEW, normalize(along), ALBEDO * 2.0, depth) * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
}
