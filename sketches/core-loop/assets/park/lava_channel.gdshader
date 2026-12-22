shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_metres = 9.0;

varying vec3 v_world;
varying vec3 v_face;
varying float v_local_x;
varying float v_local_z;

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * world_patch(p);
		p = rot * p * 2.04 + vec2(11.3, 4.7);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	v_local_x = VERTEX.x;
	v_local_z = VERTEX.z;
	v_face = MODEL_NORMAL_MATRIX * NORMAL;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 base_col;
	if (world_column_m > 0.0) {
		vec4 field = world_deposit_at(v_world);
		Surface lining = world_ground(v_world, normalize(v_face), world_deposit_masks(v_world, field, 0.0), 0.0);
		base_col = lining.albedo;
		NORMAL = normalize(mat3(VIEW_MATRIX) * lining.normal);
		ROUGHNESS = lining.roughness;
		AO = lining.occlusion;
	} else {
		vec2 uv = v_world.xz / tile_metres;
		base_col = texture(albedo_tex, uv).rgb;
		NORMAL_MAP = texture(normal_tex, uv).rgb;
		ROUGHNESS = texture(rough_tex, uv).r;
	}
	// Domain-warped organic primary cooling lava vein following the channel centreline
	vec2 wp = v_world.xz;
	float warp_a = (fbm(wp * 0.065 + vec2(1.7, 9.2)) - 0.5) * 6.0;
	float warp_b = (fbm(wp * 0.19 + vec2(5.4, 2.1)) - 0.5) * 2.0;
	float vein_dist = abs(v_local_x + warp_a + warp_b);

	// Swell and pinch width naturally along the flow (0.38 m to 1.95 m half-width)
	float swell = fbm(vec2(v_local_z * 0.055, v_world.x * 0.04) + vec2(3.1, 7.9));
	float pinch = smoothstep(0.18, 0.85, swell);
	float half_w = mix(0.38, 1.95, pinch);

	// Keep molten lava cleanly inside the trough floor away from outer edges and ends
	float floor_fade = 1.0 - smoothstep(4.2, 8.8, abs(v_local_x));
	float end_fade = smoothstep(0.0, 3.5, v_local_z) * (1.0 - smoothstep(52.0, 58.0, v_local_z));
	// Secondary branching fissures forking organically outward across the trough floor
	float branch_field = fbm(wp * 0.16 + vec2(warp_b * 0.45, -warp_a * 0.18));
	float ridge = abs(branch_field - 0.5);
	float branch_env = (1.0 - smoothstep(1.1, 7.2, vein_dist)) * floor_fade * end_fade;
	float branch_w = mix(0.028, 0.085, fbm(wp * 0.31 + vec2(4.2, 1.3)));
	float edge_width = fwidth(ridge);
	float branch_glow = (1.0 - smoothstep(branch_w * 0.25, branch_w + edge_width, ridge)) * branch_env;
	branch_glow *= 1.0 - smoothstep(0.036, 0.13, edge_width);
	float branch_crust = (1.0 - smoothstep(branch_w, branch_w * 2.4, ridge)) * branch_env;

	// Primary vein glow & dark cooled slag crust bevel
	float aa = max(fwidth(vein_dist), 0.04);
	float vein_edge = (1.0 - smoothstep(half_w * 0.35, half_w + aa, vein_dist)) * floor_fade * end_fade;
	float vein_core = (1.0 - smoothstep(half_w * 0.08, half_w * 0.52 + aa, vein_dist)) * floor_fade * end_fade;
	float crust_band = (1.0 - smoothstep(half_w * 0.75, half_w * 1.95 + 0.5, vein_dist)) * (1.0 - vein_edge) * floor_fade;

	// Break up cooling surface crust so widest pools glow deepest molten amber-gold
	float crust_skin = fbm(wp * 0.52 + vec2(TIME * 0.025, 0.0));
	float heat_mod = mix(0.62, 1.0, pinch) * smoothstep(0.18, 0.78, 1.0 - crust_skin * 0.55 + vein_core * 0.45);
	float molten_mask = clamp(max(vein_edge * heat_mod, branch_glow * 0.78), 0.0, 1.0);
	float core_mask = clamp(vein_core * heat_mod * (0.45 + 0.55 * pinch) + branch_glow * 0.32, 0.0, 1.0);

	// Dark cooled basalt crust framing the glowing vein and forks
	float all_crust = clamp(max(crust_band, branch_crust * 0.85), 0.0, 1.0);
	base_col = mix(base_col, vec3(0.018, 0.017, 0.022), all_crust * 0.88);

	// Warm ember -> deep orange -> bright amber-gold in widest cores
	vec3 ember_dim = vec3(0.26, 0.055, 0.010);
	vec3 ember_hot = vec3(0.95, 0.34, 0.045);
	vec3 ember_core = vec3(1.00, 0.76, 0.24);
	vec3 lava_col = mix(ember_dim, ember_hot, smoothstep(0.12, 0.62, molten_mask));
	lava_col = mix(lava_col, ember_core, smoothstep(0.42, 0.92, core_mask));

	ALBEDO = mix(base_col, lava_col * 0.45, molten_mask * 0.82);
	ROUGHNESS = mix(ROUGHNESS, 0.41, molten_mask);
	EMISSION = lava_col * (molten_mask * mix(0.62, 1.0, core_mask));
}
