shader_type spatial;
#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Basalt ride surface for the Sinkhole lava tubes and galleries.
// Shares the underlying rock with basalt_wall.gdshader via world_rock(), then
// lays a dark vesicular glass skin across the steep carve band with:
//   - fine transverse pahoehoe ropes near the top
//   - stretched longitudinal flow lines lower down
//   - a broken, uneven pale mineral line marking where the steep carve begins
//   - subtle dust/varnish perched on real 3D tide-line ledges and drip curtains
// Vertex COLOR_0: r = mineral dust/shelf sediment, g = glass skin weight (0 = bare rock / drift pick rock), b = dark varnish.
// UV: x = signed lateral distance in metres from band_start (0 = carve lip, >0 = climbing toward crest), y = arc distance along ride in metres.

uniform bool drift_picks = false;

varying vec3 v_pos;
varying vec3 v_nrm;

void vertex() {
	v_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_nrm = MODEL_NORMAL_MATRIX * NORMAL;
}

float _hash_s(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float _fbm_bank(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 m = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += a * world_patch(p);
		p = m * p * 2.07 + vec2(3.7, 1.9);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(v_nrm);
	if (!FRONT_FACING) { n = -n; }

	vec4 paint = paint_in_range(COLOR);
	float glass_w = smoothstep(0.08, 0.65, paint.g);
	// On meshes without bank color mask (e.g. slabs/lips arriving white from glTF), fall back to plain world basalt.
	bool is_white = all(greaterThan(COLOR.rgb, vec3(0.995)));
	float dust = is_white ? 0.25 : paint.r;
	float varnish = is_white ? 0.0 : paint.b;
	if (is_white) {
		glass_w = 0.0;
	}

	Surface rock = world_rock(v_pos, n, clamp(dust * 0.85, 0.0, 1.0), 0.0);

	// Distance-aware filter widths to prevent shimmering at distance.
	float px_w = max(length(dFdx(v_pos)), length(dFdy(v_pos)));
	float fine_fade = 1.0 - smoothstep(0.03, 0.20, px_w);
	float mid_fade = 1.0 - smoothstep(0.08, 0.48, px_w);

	if (glass_w < 0.01) {
		// Non-glass rock: miners' drift gets angled pick marks instead of obsidian glass; slabs stay plain world basalt.
		vec3 base_col = rock.albedo * mix(vec3(1.0), vec3(0.46, 0.44, 0.45), varnish * 0.65);
		vec3 out_n = rock.normal;
		float out_rough = mix(rock.roughness, 0.78, varnish * 0.30);
		float out_ao = rock.occlusion;
		if (drift_picks && !is_white) {
			vec2 p_pick = vec2(UV.y * 1.45 + UV.x * 0.38, UV.x * 1.95 - UV.y * 0.22);
			vec2 cell = floor(p_pick);
			vec2 f = fract(p_pick) - 0.5;
			float j = _hash_s(cell);
			float ang = (j - 0.5) * 0.55 + 0.45;
			vec2 rot = vec2(f.x * cos(ang) - f.y * sin(ang), f.x * sin(ang) + f.y * cos(ang));
			float stroke = (1.0 - smoothstep(0.025, 0.095, abs(rot.y)))
				* (1.0 - smoothstep(0.18, 0.38, abs(rot.x)))
				* step(0.32, j) * mid_fade;
			float fresh = stroke * (0.45 + 0.55 * _hash_s(cell + vec2(4.1, 7.7)));
			// Freshly chipped basalt marks catch slightly lighter matte stone and carve shallow linear scars.
			base_col = mix(base_col, base_col * 1.38 + vec3(0.035, 0.032, 0.028), fresh * 0.72);
			vec3 side_d = normalize(vec3(dFdx(v_pos).x, 0.35, dFdx(v_pos).z));
			out_n = normalize(rock.normal + side_d * (rot.y * stroke * 1.4));
			out_rough = mix(out_rough, 0.92, fresh * 0.75);
			out_ao *= 1.0 - fresh * 0.28;
		}
		ALBEDO = base_col;
		NORMAL = normalize(mat3(VIEW_MATRIX) * out_n);
		ROUGHNESS = out_rough;
		SPECULAR = 0.28;
		AO = out_ao;
		AO_LIGHT_AFFECT = 0.46;
	} else {
		float across = UV.x;
		float along = UV.y;
		// Normalize wall climb roughly 0 (carve lip) .. 1 (crest at ~5 m).
		float bank_t = clamp(across / 4.8, 0.0, 1.0);

		// Organic meandering edge where the dark shiny carve glass begins (no saw teeth).
		float edge_warp = (_fbm_bank(vec2(along * 0.11, 2.3)) - 0.5) * 0.56
			+ (world_patch(vec2(along * 0.43, 5.7)) - 0.5) * 0.14;
		float rel = across - edge_warp;

		// Inside the carve band (above the lip toward the crest).
		float in_glass = smoothstep(-0.18, 0.22, rel) * glass_w;

		// Soft feather at the very inner edge (first 0.35 m of apron) to blend seamlessly into terrain without hard lip.
		float inner_blend = smoothstep(-0.82, -0.05, across);

		// Broken, uneven pale mineral line marking the edge: 5 to 20 cm wide, with organic gaps.
		float line_w = mix(0.03, 0.11, world_patch(vec2(along * 0.21, 11.4)));
		float gap_noise = _fbm_bank(vec2(along * 0.085, 19.2));
		float line_gap = smoothstep(0.36, 0.64, gap_noise);
		float edge_line = (1.0 - smoothstep(line_w * 0.35, line_w + px_w * 0.85, abs(rel)))
			* line_gap * glass_w * (1.0 - smoothstep(0.18, 0.65, px_w));

		// Broad cooling skin variation over 4-16 m (prevents tiling feel).
		float patch_lg = world_patch(vec2(along * 0.07 + v_pos.x * 0.03, across * 0.23 + v_pos.y * 0.09));
		float patch_md = _fbm_bank(vec2(along * 0.22, across * 0.75 + 4.1));

		// 1) Fine transverse ropes near the top of the bank (curved by flow drag).
		float top_w = smoothstep(0.42, 0.84, bank_t);
		float rope_drag = across * 0.32 + (_fbm_bank(vec2(along * 0.18, across * 0.35)) - 0.5) * 1.15;
		float rope_coord = (along + rope_drag) * 2.55;
		float rope_wave = sin(rope_coord * 6.28318 + sin(rope_coord * 1.73) * 1.1);
		float rope_crest = pow(0.5 + 0.5 * rope_wave, 2.2) * top_w * mid_fade;
		float rope_slope = cos(rope_coord * 6.28318 + sin(rope_coord * 1.73) * 1.1) * top_w * mid_fade;

		// 2) Longitudinal flow lines along +Z lower down on the bank.
		float low_w = 1.0 - smoothstep(0.28, 0.78, bank_t);
		float flow_shift = (world_patch(vec2(along * 0.09, across * 0.5)) - 0.5) * 0.55;
		float streak_a = world_patch(vec2(along * 0.16, (across + flow_shift) * 3.8));
		float streak_b = world_patch(vec2(along * 0.34 + 5.1, (across - flow_shift * 0.5) * 8.2));
		float flow_rib = (streak_a * 0.65 + streak_b * 0.35 - 0.5) * low_w * mid_fade;
		float flow_grad = (world_patch(vec2(along * 0.16, (across + flow_shift + 0.08) * 3.8)) - streak_a) * low_w * mid_fade;

		// 3) Fine vesicular gas pits / bubbles on close-up glass skin (like lava-tube-interior-01).
		float pit_n = world_patch(vec2(along * 9.5, across * 11.2));
		float pit_n2 = world_patch(vec2(along * 21.0 + 3.1, across * 23.0 - 1.7));
		float pit_mask = smoothstep(0.76, 0.90, pit_n * 0.65 + pit_n2 * 0.35) * fine_fade * in_glass;

		// Soft dust/ash on the upper tide shelves and outer lip blending into the levees.
		float shelf_dust = clamp(dust * (0.55 + 0.45 * patch_md), 0.0, 1.0);
		float crest_dust = smoothstep(0.84, 1.0, bank_t) * (0.45 + 0.55 * patch_lg);

		// Construct world-space normal perturbation from ropes, flow streaks, and pits.
		vec3 dp1 = dFdx(v_pos);
		vec3 dp2 = dFdy(v_pos);
		vec2 duv1 = dFdx(UV);
		vec2 duv2 = dFdy(UV);
		float det = duv1.x * duv2.y - duv1.y * duv2.x;
		vec3 t_across = vec3(1.0, 0.0, 0.0);
		vec3 t_along = vec3(0.0, 0.0, 1.0);
		if (abs(det) > 1e-6) {
			vec3 ta = (dp1 * duv2.y - dp2 * duv1.y) / det;
			vec3 tl = (dp2 * duv1.x - dp1 * duv2.x) / det;
			if (dot(ta, ta) > 1e-8) { t_across = normalize(ta); }
			if (dot(tl, tl) > 1e-8) { t_along = normalize(tl); }
		} else {
			vec3 fb = cross(n, vec3(0.0, 1.0, 0.0));
			if (dot(fb, fb) > 1e-8) { t_along = normalize(fb); }
			vec3 fa = cross(n, t_along);
			if (dot(fa, fa) > 1e-8) { t_across = normalize(fa); }
		}

		vec3 glass_n = normalize(
			rock.normal
			+ t_along * (rope_slope * 0.24)
			+ t_across * (flow_grad * 0.42)
			- n * (pit_mask * 0.12)
		);
		// Blend glass normal smoothly back to rock normal outside the glass band.
		vec3 final_n = normalize(mix(rock.normal, glass_n, in_glass * inner_blend * (0.85 - shelf_dust * 0.35)));

		// Palette: cooled dark basalt glass (charcoal obsidian, subtle warm-cool shifts from world rock).
		vec3 glass_dark = mix(vec3(0.026, 0.028, 0.033), vec3(0.048, 0.046, 0.050), patch_lg);
		vec3 glass_sheen = mix(vec3(0.068, 0.070, 0.078), vec3(0.095, 0.088, 0.080), patch_md);
		vec3 obsidian_col = mix(glass_dark, glass_sheen, clamp(rope_crest * 0.55 + flow_rib * 0.65 + 0.15 * varnish, 0.0, 1.0));
		// Subtle warm iron/rust staining tucked along tide shelves (never loud orange stripes).
		vec3 shelf_col = mix(rock.albedo * 1.15, vec3(0.24, 0.17, 0.125), 0.35 * patch_md);
		vec3 mineral_col = vec3(0.42, 0.39, 0.33);

		vec3 albedo = mix(rock.albedo * 0.92, obsidian_col, in_glass);
		albedo = mix(albedo, shelf_col, shelf_dust * 0.58 * in_glass + crest_dust * 0.32);
		albedo = mix(albedo, rock.albedo * 0.42, pit_mask * 0.35);
		albedo = mix(albedo, mineral_col, edge_line * 0.72);

		// Glassy specular roughness: darker & shinier above the carve line, rougher on dusty shelves and mineral line.
		float glass_rough = clamp(0.18 + 0.12 * (1.0 - patch_md) - 0.06 * rope_crest - 0.05 * flow_rib + 0.24 * pit_mask, 0.12, 0.48);
		float roughness = mix(rock.roughness, glass_rough, in_glass);
		roughness = mix(roughness, 0.80, clamp(shelf_dust * 0.7 + crest_dust * 0.4 + edge_line * 0.85, 0.0, 1.0));

		// Smooth AO darkens tide troughs and rope valleys slightly.
		float ao = rock.occlusion * mix(1.0, 0.78 + 0.22 * rope_crest, top_w * in_glass * 0.45);
		ao *= 1.0 - pit_mask * 0.42;

		ALBEDO = albedo;
		NORMAL = normalize(mat3(VIEW_MATRIX) * final_n);
		ROUGHNESS = roughness;
		SPECULAR = mix(0.32, 0.68, in_glass * (1.0 - shelf_dust * 0.5));
		METALLIC = 0.0;
		AO = clamp(ao, 0.15, 1.0);
		AO_LIGHT_AFFECT = 0.48;
	}
}
