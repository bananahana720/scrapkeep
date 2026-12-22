shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The Sinkhole's broken crust, its columns and rubble: one atlas baked from the dense models
// (tools/blender/park/basalt_crust.py), with fine rock grain laid over it in world metres because the
// atlas alone goes soft beside the ball. Whatever stands between the lens and the ball opens up.
#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grain_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grain_metres = 3.4;
uniform float grain_mean = 0.36;
uniform float grain_strength : hint_range(0.0, 1.0) = 0.55;
uniform float gain = 1.0;

// Same number as TONE_KEEP in basalt_crust.py.
const float TONE_KEEP = 0.7;

varying vec3 v_world;
varying vec3 v_world_normal;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
	vec3 side = pow(abs(v_world_normal), vec3(4.0));
	side /= side.x + side.y + side.z;
	vec3 at = v_world / grain_metres;
	vec3 grain = texture(grain_tex, at.zy).rgb * side.x + texture(grain_tex, at.xz).rgb * side.y + texture(grain_tex, at.xy).rgb * side.z;
	float fine = clamp(dot(grain, vec3(0.3, 0.59, 0.11)) / grain_mean, 0.35, 1.9);
	vec3 tone = COLOR.rgb / TONE_KEEP;
	ALBEDO = texture(albedo_tex, UV).rgb * tone * gain * mix(1.0, fine, grain_strength);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = clamp(0.92 - 0.12 * fine, 0.6, 0.95);
	SPECULAR = 0.35;
}
