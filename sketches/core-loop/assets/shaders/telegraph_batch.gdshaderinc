// Batched MultiMesh telegraph shader (assets/shaders/telegraph_batch.gdshaderinc).
// Used by Threat.Painter.BatchPool to draw pooled non-driven & tinted layers
// with exact visual parity to telegraph_mark.gdshaderinc.
#ifdef DEPTH_AWARE
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
uniform float depth_pull = 0.3;
#else
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, depth_test_disabled;
#endif

#ifdef STRIPES
#include "res://assets/shaders/impact_stripe.gdshaderinc"
uniform float stripe_pitch = 0.5;
uniform float stripe_tape = 0.0;
// 1: red light. Bars only where the fill has reached, a faint wash everywhere else.
uniform float stripe_lamp = 0.0;
uniform vec3 tape_dark : source_color = vec3(0.55);
uniform float tape_share = 0.35;
uniform vec3 hazard_col : source_color = vec3(1.0, 0.353, 0.235);
#endif
uniform vec3 ink_col : source_color = vec3(0.141, 0.165, 0.157);
uniform float is_fill = 0.0;
uniform float is_fence = 0.0;
uniform vec2 lens = vec2(1.0, 3.0);

varying vec2 world_xz;
varying float v_rel_y;

void vertex() {
	if (!OUTPUT_IS_SRGB) {
		COLOR.rgb = mix(
				pow((COLOR.rgb + vec3(0.055)) * (1.0 / (1.0 + 0.055)), vec3(2.4)),
				COLOR.rgb * (1.0 / 12.92),
				lessThan(COLOR.rgb, vec3(0.04045)));
	}
#ifdef BATCH_RADIAL
	float r = mix(INSTANCE_CUSTOM.x, 1.0, VERTEX.x);
	float ang = INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.z * VERTEX.z;
	VERTEX = vec3(cos(ang) * r, 0.0, sin(ang) * r);
	v_rel_y = 0.0;
#else
	v_rel_y = is_fence > 0.5
			? (INSTANCE_CUSTOM.x + (INSTANCE_CUSTOM.y - INSTANCE_CUSTOM.x) * VERTEX.x + (INSTANCE_CUSTOM.z - INSTANCE_CUSTOM.x) * VERTEX.z)
			: 0.0;
#endif
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_xz = world.xz;
#ifdef DEPTH_AWARE
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float far = length(eye.xyz);
	vec4 pulled = PROJECTION_MATRIX * vec4(eye.xyz * (max(far - depth_pull, 0.05) / max(far, 0.0001)), 1.0);
	POSITION = PROJECTION_MATRIX * eye;
	POSITION.z = pulled.z / pulled.w * POSITION.w;
#endif
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
#ifdef STRIPES
	float diag = (world_xz.x * 0.90 - world_xz.y * 0.44) / (stripe_pitch * 1.65);
	float saw = abs(fract(diag) - 0.5) * 2.0;
	float dark_w = stripe_tape > 0.5 ? clamp(tape_share + 0.12, 0.25, 0.62) : 0.48;
	float fw = clamp(fwidth(diag) * 2.0, 0.004, 0.28);
	float is_light = smoothstep(dark_w - fw, dark_w + fw, saw);
	is_light = mix(is_light, 0.43, impact_stripe_blend(world_xz) * is_fill);
	vec3 stripe_rgb = stripe_tape > 0.5
			? mix(tape_dark * 0.56, vec3(1.18), is_light)
			: mix(ink_col, hazard_col, is_light);
	vec4 albedo_tex = vec4(stripe_rgb, 1.0) * COLOR;
	if (stripe_lamp > 0.5) {
		float bar = smoothstep(0.42 - fw, 0.42 + fw, saw);
		bar = mix(bar, 0.58, impact_stripe_blend(world_xz) * is_fill);
		albedo_tex = COLOR * vec4(vec3(1.0), mix(1.0, mix(0.16, 1.9, bar), is_fill));
	}
#else
	vec4 albedo_tex = COLOR;
#endif
	vec3 col = albedo_tex.rgb;
	if (is_fence > 0.5) {
		float rail_lift = smoothstep(1.2, 3.0, v_rel_y);
		col = mix(col, min(col * 1.18, vec3(1.0)), rail_lift * 0.4);
	}
	ALBEDO = col;
	float lens_fade = smoothstep(lens.x, lens.y, length(VERTEX)) * chase_coverage(VERTEX, VIEW_MATRIX);
	if (lens_fade <= 0.002) {
		discard;
	}
	ALPHA = albedo_tex.a * lens_fade;
}
