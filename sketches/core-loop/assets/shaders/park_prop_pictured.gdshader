shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// A prop that wears pictures of its own (tools/tripo/bring.py makes them): its colour, its relief, and how shaded, rough and
// metallic it is. The park still settles on it, as on its neighbours with plain paint (park_prop.gdshader): sand on what
// faces up, splashed dirt at the foot. From afar such a prop is drawn in plain paint with all the others.
#include "res://assets/shaders/surface_wear.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
// Red: shade in the folds. Green: roughness. Blue: metal.
uniform sampler2D stuff : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 dust : source_color = vec3(0.7765, 0.6353, 0.4549);
uniform vec3 grime : source_color = vec3(0.1412, 0.1647, 0.1569);

varying vec3 world;
varying vec3 world_normal;
varying float height;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
	height = world.y - MODEL_MATRIX[3].y;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = normalize(world_normal);
	Wear s = surface_wear(world, n);
	vec3 col = texture(picture, UV).rgb;
	vec3 how = texture(stuff, UV).rgb;
	float foot = max(height, 0.0);
	float lies = smoothstep(0.5, 0.95, n.y) * smoothstep(0.15, 1.0, s.far.x * 0.6 + s.near.x * 0.25 + s.near.y * 0.15) * 0.32;
	float splash = (1.0 - smoothstep(0.0, 0.35 + 0.8 * s.far.x, foot)) * 0.35 * (0.6 + 0.6 * s.near.y);
	float seat = 1.0 - smoothstep(0.0, 0.22, foot);
	col = mix(col, dust * (0.82 + 0.3 * s.near.y), lies);
	col = mix(col, mix(grime * 0.55, dust * 0.34, s.near.x), splash) * (1.0 - 0.28 * seat);
	ALBEDO = col;
	NORMAL_MAP = texture(relief, UV).rgb;
	ROUGHNESS = mix(how.g, 0.95, max(lies, splash));
	METALLIC = how.b * (1.0 - max(lies, splash));
	AO = how.r * (1.0 - 0.35 * seat);
	AO_LIGHT_AFFECT = 0.5;
}
