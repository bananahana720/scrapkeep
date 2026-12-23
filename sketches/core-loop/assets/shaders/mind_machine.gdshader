shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Unified PBR shader for The Mind clockworks machine and clock-case hall.
// Uses the packed 4x2 1024px CC0 stack (mind_ah / mind_nr):
//   0 blue_metal_plate        (painted blue-grey cast iron ~sRGB 88,101,112)
//   1 metal_plate_02          (pebble cast iron skin / worn bare dark iron)
//   2 rust_coarse_01          (rust only where water stands / sharp enamel chips)
//   3 brown_leather           (thick split welding gauntlet leather)
//   4 old_sandstone_02        (pale hall ashlar stone option A)
//   5 sandstone_brick_wall_01 (coursed ashlar stone option B)
//   6 marble_cliff_04         (pillar top collar rock)
//   7 metal_plate             (grating / treadplate for ramp & gallery)
//
// Zero sun-dependent tinting, zero drawn ink lines, zero soft round blots,
// zero cell+1.0 hashes (uses floor(c + d + 0.5)).
// Vertex color R = baked edge wear, G = moisture/rust mask, B = oil/corner AO.

#include "res://assets/shaders/chase_clearance.gdshaderinc"

uniform sampler2DArray mind_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray mind_nr : filter_linear_mipmap_anisotropic, repeat_enable;
// 0=mn_iron, 1=mn_brass, 2=mn_enamel, 3=mn_oiled_iron, 4=mn_leather, 5=mn_cuff_band,
// 6=mn_guide, 7=mn_sign_plate, 8=mn_sign_bar, 9=hall_ashlar_bank, 10=hall_rib_iron, 11=mn_weak_green
uniform int slot_mode = 0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float dim_factor = 1.0;
uniform float chase_cut_max_dist = 16.0;

varying vec3 v_col;
varying vec3 v_local;

vec2 next_cell(vec2 c, vec2 d) {
	return floor(c + d + 0.5);
}

float h21(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	v_col = COLOR.rgb;
	v_local = VERTEX;
}

void fragment() {
	if (!IN_SHADOW_PASS && horde_sight_ball.w > 0.0) {
		vec3 _cb = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
		if (length(_cb) < chase_cut_max_dist) {
			float _cov = chase_coverage(VERTEX, VIEW_MATRIX);
			float _tight = smoothstep(0.32, 0.52, _cov);
			if (_tight < 1.0 && _tight <= fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))))) {
				discard;
			}
		}
	}

	float edge = clamp(v_col.r, 0.0, 1.0);
	float wet_rust = clamp(v_col.g, 0.0, 1.0);
	float oil = clamp(v_col.b, 0.0, 1.0);

	vec3 albedo = vec3(0.35);
	float rough = 0.55;
	float metal = 0.25;
	float ao = 1.0 - oil * 0.35;
	vec3 n_map = vec3(0.5, 0.5, 1.0);
	float n_depth = 0.32;
	vec3 emission = vec3(0.0);

	if (slot_mode == 0) {
		// Painted cool blue-grey cast iron (turret-clock-00.jpg): slate-blue pebble skin, dark steel wear on sharp edges, ZERO red rust bleed!
		vec4 blue = texture(mind_ah, vec3(UV * 0.9, 0.0));
		vec4 cast_nr = texture(mind_nr, vec3(UV * 1.4, 1.0));
		float b_lum = dot(blue.rgb, vec3(0.299, 0.587, 0.114));
		vec3 paint = mix(vec3(b_lum), blue.rgb, 0.45) * vec3(0.88, 1.08, 1.32);
		paint = mix(vec3(0.115, 0.158, 0.212), paint, 0.48); // cool blue-grey cast iron
		vec3 bare_iron = vec3(0.068, 0.078, 0.095);
		float wear = smoothstep(0.62, 0.86, edge * (0.55 + 0.65 * cast_nr.a));
		albedo = mix(paint, bare_iron, wear * 0.68);
		metal = mix(0.42, 0.86, wear);
		rough = mix(clamp(cast_nr.a * 0.72, 0.42, 0.62), 0.28, wear);
		n_map = cast_nr.rgb;
		n_depth = 0.24;
	} else if (slot_mode == 1) {
		// Yellow brass (shifted clearly from orange toward yellow under warm dusk sun!):
		vec4 skin = texture(mind_nr, vec3(UV * 1.3, 1.0));
		vec3 polished = vec3(0.54, 0.46, 0.12);
		vec3 patina = vec3(0.19, 0.175, 0.055);
		float shin = clamp(edge * 0.75 + (1.0 - oil) * 0.48, 0.0, 1.0);
		albedo = mix(patina, polished, shin);
		metal = mix(0.58, 0.90, shin);
		rough = mix(0.56, 0.28, shin);
		n_map = skin.rgb;
		n_depth = 0.14;
	} else if (slot_mode == 2) {
		// Smooth chalky cream vitreous enamel (sRGB ~220,210,188), tiny dark-iron chips only at sharpest edges (zero streaks, zero red rust flood!).
		vec4 rust = texture(mind_ah, vec3(UV * 1.8, 2.0));
		vec4 nr = texture(mind_nr, vec3(UV * 1.1, 1.0));
		vec3 cream = vec3(0.70, 0.64, 0.52) * tint.rgb;
		float chip = smoothstep(0.88, 0.92, edge * (0.45 + 0.72 * rust.a));
		float ring = smoothstep(0.82, 0.88, edge * (0.45 + 0.72 * rust.a)) * (1.0 - chip);
		albedo = mix(cream, vec3(0.09, 0.095, 0.105), ring * 0.55);
		albedo = mix(albedo, vec3(0.095, 0.10, 0.112), chip * 0.85);
		rough = mix(0.24, 0.68, chip);
		metal = mix(0.04, 0.56, chip);
		n_map = nr.rgb;
		n_depth = mix(0.015, 0.24, chip);
	} else if (slot_mode == 3) {
		// Dark blued oiled iron (dial hands, clock-hand girder, mullions, shafts, chain, lamp cage).
		vec4 plate = texture(mind_ah, vec3(UV * 1.4, 1.0));
		vec4 nr = texture(mind_nr, vec3(UV * 1.4, 1.0));
		albedo = mix(vec3(0.028, 0.036, 0.052), plate.rgb * vec3(0.22, 0.26, 0.34), 0.30 + 0.32 * edge);
		metal = 0.82;
		rough = mix(0.40, 0.24, edge);
		n_map = nr.rgb;
		n_depth = 0.18;
	} else if (slot_mode == 4) {
		// Thick split welding gauntlet leather (brown_leather); darker & shinier where worn/oiled.
		vec4 lth = texture(mind_ah, vec3(UV * 2.2, 3.0));
		vec4 lth_nr = texture(mind_nr, vec3(UV * 2.2, 3.0));
		albedo = lth.rgb * mix(vec3(0.86, 0.76, 0.68), vec3(0.42, 0.34, 0.28), edge * 0.5 + oil * 0.5);
		metal = 0.03;
		rough = mix(clamp(lth_nr.a * 0.95, 0.52, 0.86), 0.32, oil * 0.7);
		n_map = lth_nr.rgb;
		n_depth = 0.42;
	} else if (slot_mode == 5) {
		// Cuff identification band (painted canvas/leather trim, muted so red/green stay reserved!).
		vec4 lth = texture(mind_ah, vec3(UV * 2.2, 3.0));
		vec4 lth_nr = texture(mind_nr, vec3(UV * 2.2, 3.0));
		float lum = dot(lth.rgb, vec3(0.299, 0.587, 0.114));
		albedo = mix(vec3(lum), lth.rgb, 0.3) * tint.rgb * 1.15;
		metal = 0.08;
		rough = 0.58;
		n_map = lth_nr.rgb;
		n_depth = 0.26;
	} else if (slot_mode == 6) {
		// mn_guide: worn yellow brass guide chevron / hook ring (readable from 30 m, subtle warm sheen, zero bloom halo!).
		albedo = vec3(0.76, 0.68, 0.22);
		metal = 0.74;
		rough = 0.28;
		emission = vec3(0.15, 0.13, 0.035) * dim_factor;
	} else if (slot_mode == 7) {
		// mn_sign_plate: weathered slate-charcoal enamel stop plate (crisp contrast vs warm brown leather, zero bright red!).
		vec4 rust = texture(mind_ah, vec3(UV * 1.6, 2.0));
		vec4 nr = texture(mind_nr, vec3(UV * 1.4, 1.0));
		float chip = smoothstep(0.74, 0.80, edge * 0.55 + rust.a * 0.65);
		albedo = mix(vec3(0.125, 0.145, 0.168) * tint.rgb, vec3(0.075, 0.068, 0.062), chip * 0.85);
		metal = mix(0.32, 0.72, chip);
		rough = mix(0.36, 0.72, chip);
		n_map = nr.rgb;
		n_depth = mix(0.14, 0.34, chip);
	} else if (slot_mode == 8) {
		// mn_sign_bar: cream painted bar across the stop plate.
		vec4 nr = texture(mind_nr, vec3(UV * 1.4, 1.0));
		albedo = vec3(0.72, 0.67, 0.56);
		metal = 0.08;
		rough = 0.44;
		n_map = nr.rgb;
		n_depth = 0.10;
	} else if (slot_mode == 9) {
		// Hall curved clock-case wall: pale ashlar blocks 1.6 x 0.8 m laid strictly along arc length, zero fanning.
		float r = max(length(v_local.xz), 0.001);
		float ang = atan(v_local.z, v_local.x);
		float arc_u = ang * 40.0;
		float row_i = floor(v_local.y / 0.8);
		float u_s = arc_u + mod(row_i, 2.0) * 0.8;
		vec2 cell = vec2(floor(u_s / 1.6), row_i);
		vec2 cf = vec2(fract(u_s / 1.6), fract(v_local.y / 0.8));
		float seed = h21(cell + vec2(3.7, 11.3));
		float layer = (seed > 0.45) ? 4.0 : 5.0;
		vec4 st_ah = texture(mind_ah, vec3(vec2(u_s + seed * 1.3, v_local.y) / 2.4, layer));
		vec4 st_nr = texture(mind_nr, vec3(vec2(u_s + seed * 1.3, v_local.y) / 2.4, layer));
		float st_l = dot(st_ah.rgb, vec3(0.299, 0.587, 0.114));
		// Keep both stone layers at one calm pale limestone value (subtle per-block shift, ZERO checkerboard!).
		float target_l = mix(0.46, 0.56, seed);
		vec3 norm_st = st_ah.rgb * (target_l / max(st_l, 0.08));
		vec3 block_col = mix(vec3(target_l), norm_st, 0.24) * vec3(1.04, 1.01, 0.96);
		float joint = max(1.0 - smoothstep(0.01, 0.025, min(cf.x, 1.0 - cf.x) * 1.6),
		                  1.0 - smoothstep(0.01, 0.025, min(cf.y, 1.0 - cf.y) * 0.8));
		// Subtle darker worn rolling band around mid-wall height where balls and trolleys ride.
		float wear_band = smoothstep(0.8, 2.2, v_local.y) * (1.0 - smoothstep(4.2, 6.2, v_local.y));
		albedo = mix(block_col, vec3(0.18, 0.17, 0.16), joint * 0.82);
		albedo *= mix(1.0, 0.82, wear_band * 0.65);
		ao *= mix(1.0, 0.55, joint);
		metal = 0.0;
		rough = clamp(st_nr.a * 0.92, 0.68, 0.94);
		n_map = st_nr.rgb;
		n_depth = 0.52;
	} else if (slot_mode == 10) {
		// Weathered grey-brown structural iron for hall hour ribs (reads like sunlit bell gallows, never flat black tape!).
		vec4 plate = texture(mind_ah, vec3(UV * 1.1, 1.0));
		vec4 nr = texture(mind_nr, vec3(UV * 1.1, 1.0));
		vec4 rust = texture(mind_ah, vec3(UV * 0.8, 2.0));
		vec3 base_iron = mix(vec3(0.145, 0.128, 0.114), plate.rgb * vec3(0.56, 0.50, 0.44), 0.45);
		albedo = mix(base_iron, rust.rgb * vec3(0.36, 0.25, 0.19), clamp(rust.a * 0.28, 0.0, 0.35));
		metal = 0.58;
		rough = clamp(nr.a * 0.72, 0.44, 0.68);
		n_map = nr.rgb;
		n_depth = 0.24;
	} else if (slot_mode == 11) {
		// mn_weak_green: ONLY green on the machine — weak-point lamp inside opened mn_body slats.
		vec4 nr = texture(mind_nr, vec3(UV * 1.2, 1.0));
		albedo = vec3(0.10, 0.60, 0.24);
		metal = 0.08;
		rough = 0.24;
		emission = vec3(0.14, 0.95, 0.36) * dim_factor;
		n_map = nr.rgb;
		n_depth = 0.10;
	}

	ALBEDO = albedo;
	ROUGHNESS = clamp(rough, 0.08, 0.98);
	METALLIC = clamp(metal, 0.0, 0.96);
	AO = clamp(ao, 0.25, 1.0);
	EMISSION = emission;
	NORMAL_MAP = n_map;
	NORMAL_MAP_DEPTH = n_depth;
}
