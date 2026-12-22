shader_type spatial;
render_mode cull_back, depth_draw_opaque;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Forged steel grapple shackle / eye replacing the flat crossed mint rings.
// Vertex color encodes role:
//   COLOR.r > 0.5  -> thin inlaid worn mint enamel strip
//   COLOR.r <= 0.5 -> dark forged gunmetal steel body
// Per-instance uniform `focus` blends smoothly [0..1] when in reach and aimed near.
uniform vec4 steel_color : source_color = vec4(0.18, 0.21, 0.24, 1.0);
uniform vec4 steel_edge : source_color = vec4(0.32, 0.36, 0.39, 1.0);
uniform vec4 mint_color : source_color = vec4(0.36, 0.90, 0.78, 1.0);
uniform float emit_dim = 0.72;
uniform float emit_bright = 2.65;
instance uniform float focus = 0.0;

varying float v_is_enamel;
varying vec3 v_local;
varying vec3 v_eye;

float chip_hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

void vertex() {
	v_is_enamel = COLOR.r;
	v_local = VERTEX;
	v_eye = (VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Subtle forged wear and chipped enamel along the rim.
	float chip = chip_hash(floor(v_local * 26.0));
	float worn_keep = smoothstep(0.08, 0.32, chip);
	if (v_is_enamel > 0.5) {
		float glow = mix(emit_dim, emit_bright, clamp(focus, 0.0, 1.0));
		vec3 enamel_col = mix(steel_edge.rgb, mint_color.rgb, mix(0.68, 1.0, worn_keep));
		ALBEDO = enamel_col;
		EMISSION = mint_color.rgb * (glow * mix(0.55, 1.0, worn_keep));
		ROUGHNESS = mix(0.52, 0.24, worn_keep);
		METALLIC = mix(0.45, 0.08, worn_keep);
	} else {
		float rub = smoothstep(0.35, 0.85, chip);
		ALBEDO = mix(steel_color.rgb, steel_edge.rgb, rub * 0.45);
		EMISSION = vec3(0.0);
		ROUGHNESS = mix(0.58, 0.38, rub);
		METALLIC = 0.78;
	}
	if (!IN_SHADOW_PASS && chase_cut(v_eye, VIEW_MATRIX, FRAGCOORD.xy)) {
		discard;
	}
}
