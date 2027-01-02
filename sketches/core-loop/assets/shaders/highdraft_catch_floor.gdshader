shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/env_weathering.gdshaderinc"

uniform sampler2D floor_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_roughness : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D deck_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec4 stone_tint : source_color = vec4(0.84, 0.82, 0.75, 1.0);
uniform vec4 cord_tint : source_color = vec4(0.82, 0.77, 0.65, 1.0);
uniform vec4 deck_tint : source_color = vec4(0.24, 0.34, 0.42, 1.0);
uniform float net_height = 10.0;
uniform float net_pitch = 4.0;
uniform float uv_scale = 0.092;

varying vec3 local_at;
varying vec3 local_normal;
varying vec3 world_pos;
varying vec3 world_nrm;

vec3 tri_sample(sampler2D tex, vec3 p, vec3 w) {
	vec3 sx = texture(tex, p.zy).rgb;
	vec3 sy = texture(tex, p.xz).rgb;
	vec3 sz = texture(tex, p.xy).rgb;
	return sx * w.x + sy * w.y + sz * w.z;
}

void vertex() {
	local_at = VERTEX;
	local_normal = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(world_nrm);
	vec3 w = pow(abs(wn), vec3(5.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 p = world_pos * uv_scale;

	float stone_fade = env_footprint_fade(world_pos, uv_scale, 0.25, 1.15);
	vec3 stone_tex = tri_sample(stone_albedo, p, w);
	vec3 stone_nrm = tri_sample(stone_normal, p, w);
	float stone_rgh = tri_sample(stone_roughness, p, w).r;

	// Bolt-free pale cream limestone.
	vec3 cliff_base = mix(vec3(0.76, 0.80, 0.81), vec3(0.93, 0.90, 0.83), smoothstep(0.35, 0.82, wn.y));
	vec3 stone = mix(stone_tint.rgb, cliff_base, 0.66) * mix(vec3(1.0), clamp(stone_tex * 1.18, vec3(0.38), vec3(1.24)), 0.84 * stone_fade);
	float low = smoothstep(0.02, 0.35, 0.72 - env_luma(stone_tex)) * stone_fade;
	stone = env_top_dust(stone, wn.y, 0.60 * low);

	vec2 cell = local_at.xz / net_pitch;
	vec2 width = max(fwidth(cell), vec2(0.0001));
	vec2 edge = abs(fract(cell + 0.5) - 0.5);
	float resolved = 1.0 - smoothstep(0.16, 0.48, max(width.x, width.y));
	float catch_floor = (1.0 - smoothstep(net_height + 0.01, net_height + 0.10, local_at.y)) * smoothstep(0.9, 0.99, local_normal.y);
	float rope = min(edge.x, edge.y);
	if (catch_floor > 0.5 && rope * resolved > 0.12) { discard; }
	float over = mod(floor(cell.x + 0.5) + floor(cell.y + 0.5), 2.0);
	float strand = mix(cell.x, cell.y, step(edge.x, edge.y));
	float braid = sin(31.416 * (strand + rope * 0.52)) * resolved;
	float weave = 1.0 - smoothstep(0.02, 0.12, rope);
	float crossing = mix(edge.x, edge.y, over);
	vec3 steel = mix(deck_tint.rgb, cord_tint.rgb, 0.35 + 0.45 * weave + 0.1 * braid);
	vec3 net = steel * mix(0.75, 1.0, smoothstep(0.0, 0.19, crossing));
	ALBEDO = mix(stone, net, catch_floor);
	NORMAL_MAP = mix(mix(vec3(0.5, 0.5, 1.0), stone_nrm, stone_fade), vec3(0.5, 0.5, 1.0), catch_floor);
	NORMAL_MAP_DEPTH = mix(1.05 * stone_fade, 0.0, catch_floor);
	ROUGHNESS = mix(clamp(mix(0.92, mix(0.76, 0.97, stone_rgh), stone_fade), 0.72, 0.98), mix(0.58, 0.32, weave), catch_floor);
	METALLIC = mix(0.0, 0.72, catch_floor);
	SPECULAR = mix(0.18, 0.28, catch_floor);
}
