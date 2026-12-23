shader_type spatial;

// Single-draw shader for Islands anchor_cairn_{a,b,c}: wears the World 3
// granite from highdraft_surface.gdshaderinc on stone blocks, places patchy
// moss only on ledges, in joints, and at the foot, and keeps the tarred mast
// and cord, forged iron eye, and wound cream linen band crisp from 80 m against
// both stone and cloud.

#include "res://assets/shaders/world_surface.gdshaderinc"
#include "res://assets/park/highdraft_surface.gdshaderinc"
#include "res://assets/shaders/chase_clearance.gdshaderinc"

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec3 local_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	local_pos = VERTEX;
}

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 vc = COLOR.rgb;
	float max_c = max(vc.r, max(vc.g, vc.b));
	float min_c = min(vc.r, min(vc.g, vc.b));
	float luma = dot(vc, vec3(0.299, 0.587, 0.114));
	float sat = (max_c > 0.001) ? (max_c - min_c) / max_c : 0.0;

	// Classify authored vertex-color zones cleanly (immune to AO darkening):
	bool is_cream = (luma > 0.56) && (vc.r > vc.b + 0.05);
	bool is_tar = (max_c < 0.055) && (vc.r >= vc.b);
	bool is_iron = (vc.b > vc.r + 0.008) && (max_c < 0.25);

	vec3 n_w = normalize(world_nrm);
	if (is_cream) {
		// Worn cream linen hook sign: matte unbleached cloth, bright enough from 80 m.
		float weave = world_patch(local_pos.xy * 11.0 + local_pos.z * 7.0) * 0.08;
		float fold_shade = 0.90 + 0.10 * sin(local_pos.y * 14.0 + local_pos.x * 5.0);
		ALBEDO = vec3(0.95, 0.89, 0.72) * (0.94 + weave) * fold_shade;
		ROUGHNESS = 0.93;
		METALLIC = 0.0;
		SPECULAR = 0.10;
	} else if (is_tar) {
		// Dark tarred timber mast, wedges, and cord lashings framing the cream band.
		float grain = world_patch(vec2(local_pos.x * 5.0 + local_pos.z * 5.0, local_pos.y * 1.4)) * 0.02;
		ALBEDO = vec3(0.042, 0.034, 0.026) + vec3(grain);
		ROUGHNESS = 0.88;
		METALLIC = 0.02;
		SPECULAR = 0.20;
	} else if (is_iron) {
		// Forged dark gunmetal iron collar & hook eye.
		ALBEDO = vec3(0.11, 0.12, 0.135);
		ROUGHNESS = 0.48;
		METALLIC = 0.68;
		SPECULAR = 0.50;
	} else {
		// Pale World 3 granite from high_rock.
		Surface rock = high_rock(world_pos, n_w, 0.0, 0.0, world_pos);
		vec3 col = rock.albedo * mix(vec3(1.08, 1.07, 1.04), vec3(0.93, 0.92, 0.90), clamp(sat * 2.0, 0.0, 1.0));
		// Slightly darken base foot where cairn meets the deck.
		float foot_dark = 1.0 - smoothstep(0.0, 1.6, local_pos.y);
		col *= mix(1.0, 0.72, foot_dark * 0.48);

		// Patchy moss ONLY on flat ledges, in shaded joints, and at the very foot.
		// Mid-block vertical faces stay pale granite (never a green post).
		float patch_a = world_patch(world_pos.xz * 0.75 + world_pos.y * 0.55);
		float patch_b = world_patch(world_pos.xz * 1.9 - world_pos.y * 1.1);
		float clump = smoothstep(0.38, 0.74, 0.65 * patch_a + 0.35 * patch_b);
		float north_bias = mix(0.65, 1.0, clamp(-n_w.z * 0.5 + 0.5, 0.0, 1.0));

		// 1. Ledges (upward-facing stone tops).
		float ledge = smoothstep(0.56, 0.84, n_w.y) * clump * north_bias * 0.80;
		// 2. Joints & recesses (baked AO darkening + tight low-occlusion rock seams).
		float baked_crevice = 1.0 - smoothstep(0.24, 0.44, luma);
		float joint = max(baked_crevice, (1.0 - smoothstep(0.30, 0.56, rock.occlusion)) * 0.85);
		joint *= smoothstep(0.30, 0.72, patch_a) * north_bias * (1.0 - smoothstep(5.8, 6.9, local_pos.y)) * 0.72;
		// 3. Foot edge meeting the turf.
		float foot_moss = (1.0 - smoothstep(0.05, 0.95, local_pos.y)) * clump * north_bias * 0.75;

		float moss = clamp(max(ledge, max(joint, foot_moss)), 0.0, 0.82);
		vec3 moss_col = mix(vec3(0.18, 0.22, 0.11), vec3(0.29, 0.33, 0.17), patch_b);
		ALBEDO = mix(col, moss_col, moss);
		NORMAL = normalize(mat3(VIEW_MATRIX) * rock.normal);
		ROUGHNESS = mix(rock.roughness, 0.96, moss);
		METALLIC = 0.0;
		SPECULAR = 0.26;
		AO = rock.occlusion;
		AO_LIGHT_AFFECT = 0.38;
	}
}
