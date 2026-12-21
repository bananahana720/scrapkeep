shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
instance uniform vec4 state_tint : source_color = vec4(0.545098, 0.941176, 0.827451, 1.0);
uniform sampler2D steel_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D steel_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_metres = 2.2;
varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 mint = vec3(0.258183, 0.871367, 0.651406);
	float state_mask = 1.0 - step(0.02, distance(COLOR.rgb, mint));
	vec3 base = mix(COLOR.rgb, state_tint.rgb, state_mask);
	vec3 w = pow(abs(world_normal), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.001);
	vec3 p = world_pos / max(tile_metres, 0.25);
	vec3 tex = texture(steel_albedo, p.zy).rgb * w.x
		+ texture(steel_albedo, p.xz).rgb * w.y
		+ texture(steel_albedo, p.xy).rgb * w.z;
	float rough_tex = texture(steel_rough, p.zy).r * w.x
		+ texture(steel_rough, p.xz).r * w.y
		+ texture(steel_rough, p.xy).r * w.z;
	float mean_l = max(dot(textureLod(steel_albedo, vec2(0.5), 9.0).rgb, vec3(0.299, 0.587, 0.114)), 0.08);
	float lum = dot(tex, vec3(0.299, 0.587, 0.114)) / mean_l;
	float ink_seam = smoothstep(0.38, 0.74, lum);
	float brushed_hi = smoothstep(1.06, 1.38, lum);
	float top_dust = smoothstep(0.65, 0.95, world_normal.y);
	vec3 painted_steel = base * clamp(mix(vec3(lum), tex / mean_l, 0.30), vec3(0.42), vec3(1.38)) * mix(0.68, 1.06, ink_seam);
	ALBEDO = mix(painted_steel, base, state_mask * 0.65);
	float base_metal = clamp(0.18 + brushed_hi * 0.38, 0.08, 0.58);
	METALLIC = mix(mix(base_metal, 0.10, top_dust * 0.72), 0.18, state_mask);
	float base_rough = clamp(mix(0.54, 0.92, rough_tex), 0.44, 0.95);
	ROUGHNESS = mix(mix(base_rough, 0.90, top_dust * 0.65), 0.55, state_mask);
	AO = mix(0.68, 1.0, ink_seam);
	AO_LIGHT_AFFECT = 0.45;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	NORMAL = normalize(NORMAL - normalize(dx) * dFdx(lum) * 0.22 - normalize(dy) * dFdy(lum) * 0.22);
}
