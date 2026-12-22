shader_type spatial;

// Single-draw shader for Islands anchor_cairn_{a,b,c}: wears the exact World 3
// granite from highdraft_surface.gdshaderinc on stone blocks, adds weathered moss
// on the north side (-Z), and keeps the tarred mast, forged iron eye, and worn
// cream linen band crisp from 80 m against both stone and cloud.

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
		float weave = world_patch(local_pos.xy * 11.0 + local_pos.z * 7.0) * 0.07;
		ALBEDO = vec3(0.92, 0.86, 0.70) * (0.94 + weave);
		ROUGHNESS = 0.92;
		METALLIC = 0.0;
		SPECULAR = 0.12;
	} else if (is_tar) {
		// Dark tarred timber mast & wedges (strong contrast framing the cream band).
		float grain = world_patch(vec2(local_pos.x * 5.0 + local_pos.z * 5.0, local_pos.y * 1.4)) * 0.025;
		ALBEDO = vec3(0.052, 0.041, 0.032) + vec3(grain);
		ROUGHNESS = 0.86;
		METALLIC = 0.02;
		SPECULAR = 0.22;
	} else if (is_iron) {
		// Forged dark gunmetal iron collar & hook eye.
		ALBEDO = vec3(0.11, 0.12, 0.135);
		ROUGHNESS = 0.48;
		METALLIC = 0.68;
		SPECULAR = 0.50;
	} else {
		// Pale World 3 granite from high_rock (exact wall granite of 1034515b21).
		Surface rock = high_rock(world_pos, n_w, 0.0, 0.0, world_pos);
		vec3 col = rock.albedo * mix(vec3(1.06, 1.05, 1.02), vec3(0.92, 0.91, 0.89), clamp(sat * 2.0, 0.0, 1.0));
		// Slightly darken base foot where cairn sits on the deck/cloth.
		float foot = 1.0 - smoothstep(0.0, 2.2, local_pos.y);
		col *= mix(1.0, 0.68, foot * 0.55);
		// Weathered olive-sage moss on the north side (-Z) and shaded lower ledges.
		float north = smoothstep(0.10, 0.65, -n_w.z + n_w.y * 0.22);
		float patch_n = world_patch(world_pos.xz * 0.45 + world_pos.y * 0.35);
		float moss = north * smoothstep(0.28, 0.68, patch_n) * (0.45 + 0.55 * (1.0 - smoothstep(2.0, 7.2, local_pos.y)));
		vec3 moss_col = mix(vec3(0.19, 0.23, 0.13), vec3(0.29, 0.33, 0.19), patch_n);
		ALBEDO = mix(col, moss_col, clamp(moss * 0.82, 0.0, 0.82));
		NORMAL = normalize(mat3(VIEW_MATRIX) * rock.normal);
		ROUGHNESS = mix(rock.roughness, 0.96, moss);
		METALLIC = 0.0;
		SPECULAR = 0.26;
		AO = rock.occlusion;
		AO_LIGHT_AFFECT = 0.38;
	}
}
