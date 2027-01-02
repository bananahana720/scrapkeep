shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec3 ink_colour : source_color = vec3(0.08, 0.09, 0.11);
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform float alpha = 1.0;
instance uniform float heat = 0.0;
instance uniform float progress = 0.0;
varying vec3 glyph_view;
varying float v_rad;
varying float v_ang;

void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	v_rad = length(VERTEX.xz);
	v_ang = atan(VERTEX.z, VERTEX.x);
	glyph_view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Etched dual-rim hollow shockwave ring: razor bright outer lip, dark ink
	// framing line, delicate inner harmonic arc, and clean open center.
	float r = clamp((v_rad - 0.88) / 0.12, 0.0, 1.0);
	float seg = 0.84 + 0.16 * smoothstep(0.0, 0.35, abs(sin(v_ang * 4.0)));
	float outer_lip = smoothstep(0.70, 0.90, r) * (1.0 - smoothstep(0.95, 1.0, r));
	float inner_arc = smoothstep(0.14, 0.24, r) * (1.0 - smoothstep(0.28, 0.38, r)) * 0.62;
	float body_band = smoothstep(0.38, 0.56, r) * (1.0 - smoothstep(0.82, 0.94, r)) * 0.34;
	float ink_edge = (1.0 - smoothstep(0.0, 0.16, r)) * 0.72 + smoothstep(0.88, 0.97, r) * 0.65;
	float edge_fade = 1.0 - smoothstep(0.30, 1.0, progress);
	float rim_lum = max(outer_lip, inner_arc);
	vec3 col = mix(tint.rgb * 1.18, vec3(1.55, 1.50, 1.38), outer_lip * 0.78 + heat * 0.35);
	col = mix(col, ink_colour, clamp(ink_edge * 0.72, 0.0, 0.80));
	float a = max(max(rim_lum * 0.90, body_band * 0.75), ink_edge * 0.55) * seg * edge_fade;
	float lens_fade = smoothstep(2.2, 5.2, -glyph_view.z);
	ALBEDO = col;
	ALPHA = clamp(alpha * a * lens_fade * horde_coverage(glyph_view, horde_ball_view), 0.0, 0.88);
}
