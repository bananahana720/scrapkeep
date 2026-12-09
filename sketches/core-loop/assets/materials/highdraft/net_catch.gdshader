shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D net_braid_map : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D net_braid_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D net_braid_roughness : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 tint : source_color = vec4(1.0);
uniform float finish_roughness = 0.8;
uniform float finish_metallic = 0.0;
uniform vec4 cord_tint : source_color;
uniform float fade_end = 0.5;
uniform float braid_uv_scale = 0.45;
uniform float braid_strength = 0.78;
uniform float normal_depth = 0.95;
uniform vec3 shadow_cool_tint : source_color = vec3(0.32, 0.50, 0.72);
uniform vec3 key_dir = vec3(0.38, 0.68, -0.62);

varying vec3 world_at;
varying vec3 world_nrm;
varying float sag_bowl;

// World X/Z, downward deflection, radius. One independent value per 32 m batch.
uniform vec4 catch_point = vec4(0.0, 0.0, 0.0, 6.0);
uniform float visual_catch_gain = 2.0;
// World X/Z, ring radius, remaining strength. Zero strength is off.
uniform vec4 ring_a = vec4(0.0);
uniform vec4 ring_b = vec4(0.0);
// World X/Z, radius, level for the reduced-motion single pulse.
uniform vec4 pulse = vec4(0.0);
uniform vec4 ring_glow : source_color = vec4(1.0);
const float RING_WIDTH = 0.8;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float reach = length(world.xz - catch_point.xy) / max(catch_point.w, 0.001);
	float bowl = max(0.0, 1.0 - reach * reach);
	sag_bowl = bowl * bowl * clamp(catch_point.z * 4.5, 0.0, 1.0);
	VERTEX.y -= catch_point.z * visual_catch_gain * bowl * bowl;
	vec2 slope = 4.0 * catch_point.z * visual_catch_gain * bowl
		* (world.xz - catch_point.xy) / max(catch_point.w * catch_point.w, 0.0001);
	NORMAL = normalize(vec3(NORMAL.x - slope.x * NORMAL.y, NORMAL.y, NORMAL.z - slope.y * NORMAL.y));
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float footprint = max(length(dFdx(world_at)), length(dFdy(world_at)));
	ALPHA = 1.0 - smoothstep(0.10, fade_end, footprint);

	vec2 braid_uv = world_at.xz * braid_uv_scale;
	float grain_fade = env_footprint_fade(world_at, braid_uv_scale, 0.22, 0.85);
	vec3 braid_col = texture(net_braid_map, braid_uv).rgb;
	float rough_sample = texture(net_braid_roughness, braid_uv).r;

	vec3 base_col = COLOR.rgb * cord_tint.rgb;
	base_col *= mix(vec3(1.0), clamp(braid_col * 1.18, vec3(0.45), vec3(1.22)), braid_strength * grain_fade);
	base_col *= 1.0 - sag_bowl * 0.16;
	base_col = env_cool_shadow_tint(base_col, normalize(world_nrm), key_dir, shadow_cool_tint, 0.24);
	ALBEDO = base_col;

	NORMAL_MAP = texture(net_braid_normal, braid_uv).rgb;
	NORMAL_MAP_DEPTH = normal_depth * grain_fade;

	float aa = max(footprint * 0.85, 0.04);
	float reach_a = length(world_at.xz - ring_a.xy);
	float reach_b = length(world_at.xz - ring_b.xy);
	float ring_a_core = 1.0 - smoothstep(0.16, RING_WIDTH * 0.72 + aa, abs(reach_a - ring_a.z));
	float ring_a_echo = 0.42 * (1.0 - smoothstep(0.10, RING_WIDTH * 0.46 + aa, abs(reach_a - max(ring_a.z - 0.92, 0.0))));
	float ring_b_core = 1.0 - smoothstep(0.14, RING_WIDTH * 0.64 + aa, abs(reach_b - ring_b.z));
	float pulse_fill = pulse.w * (1.0 - smoothstep(0.0, max(pulse.z, 0.001), length(world_at.xz - pulse.xy)));

	float ring_peak = clamp(ring_a_core * ring_a.w + ring_b_core * ring_b.w, 0.0, 1.0);
	float glow = ring_a.w * (ring_a_core + ring_a_echo) + ring_b.w * ring_b_core + pulse_fill;
	vec3 shock_col = mix(ring_glow.rgb, vec3(1.0, 0.97, 0.88), ring_peak * 0.55);
	EMISSION = shock_col * min(glow, 1.25);

	ROUGHNESS = clamp(mix(finish_roughness, mix(0.68, 0.96, rough_sample), grain_fade), 0.55, 0.98);
	METALLIC = finish_metallic;
}
