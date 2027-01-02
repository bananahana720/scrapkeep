shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Glide wing sailcloth: raw linen in worn cream, one narrow ochre leading strip,
// two or three asymmetric older-linen stitched patches, subtle weave & sunlight backlight.
// Zero glow, zero mint, zero red. Trailing-edge flutter runs on the vertex shader.

uniform sampler2D weave_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D weave_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D weave_rough : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;

uniform vec3 cloth_color : source_color = vec3(0.94, 0.87, 0.72);
uniform vec3 ochre_strip : source_color = vec3(0.73, 0.50, 0.22);
uniform vec3 patch_old : source_color = vec3(0.79, 0.69, 0.53);
uniform vec3 patch_dark : source_color = vec3(0.68, 0.58, 0.44);
uniform vec3 thread_col : source_color = vec3(0.24, 0.17, 0.12);

uniform float wing_side = 1.0;
uniform float flutter_amp = 0.0;
uniform float flutter_speed = 8.0;
uniform float slack_k = 0.0;

// 0 with "Less motion" on: the cloth hangs still (game.gd).
global uniform float cloth_sway;

varying vec2 v_uv;

float stitch_mask(vec2 uv, vec2 p0, vec2 p1, float half_w, float dash_freq) {
	vec2 ba = p1 - p0;
	vec2 pa = uv - p0;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
	float d = length(pa - ba * h);
	float on_line = 1.0 - smoothstep(half_w * 0.5, half_w, d);
	float dash = step(0.45, fract(h * dash_freq));
	return on_line * dash;
}

float rect_patch(vec2 uv, vec2 ctr, vec2 half_sz, out float stitch_out) {
	vec2 d = abs(uv - ctr) - half_sz;
	float edge = max(d.x, d.y);
	float fill = 1.0 - smoothstep(-0.008, 0.008, edge);
	float inset = abs(edge + 0.022);
	float dash = step(0.42, fract((uv.x + uv.y) * 18.0));
	stitch_out = fill * (1.0 - smoothstep(0.004, 0.011, inset)) * dash;
	return fill;
}

void vertex() {
	v_uv = UV;
	float loose = smoothstep(0.06, 1.0, UV.y);
	float phase = TIME * flutter_speed - UV.x * 5.2 + wing_side * 1.9;
	float wave = sin(phase) * 0.72 + sin(phase * 1.93 + UV.y * 4.5) * 0.28;
	float sag_cell = sin(UV.x * 3.14159 * 3.0);
	float sag = -sag_cell * sag_cell * loose * slack_k * 0.14;
	VERTEX.y += wave * loose * loose * flutter_amp * cloth_sway + sag;
	VERTEX.z += wave * loose * flutter_amp * cloth_sway * 0.28;
}

void fragment() {
	// Fine, quiet canvas weave (4x finer than initial pass so it never reads like wood grain).
	vec2 uv_w = v_uv * vec2(10.4, 7.2);
	vec3 w_alb = texture(weave_albedo, uv_w).rgb;
	float w_luma = dot(w_alb, vec3(0.299, 0.587, 0.114));
	float w_tex = mix(1.0, clamp(w_luma * 1.12, 0.88, 1.08), 0.40);

	vec3 col = cloth_color * w_tex;

	// One narrow ochre reinforcing strip along the leading edge (UV.y < 0.17)
	float lead = 1.0 - smoothstep(0.162, 0.174, v_uv.y);
	col = mix(col, ochre_strip * mix(0.94, 1.04, w_tex - 0.05), lead);
	float hem_shadow = 1.0 - smoothstep(0.005, 0.018, abs(v_uv.y - 0.172));
	col = mix(col, col * 0.70, hem_shadow * 0.58);
	float hem_stitch = stitch_mask(v_uv, vec2(0.0, 0.188), vec2(1.0, 0.188), 0.008, 32.0);
	col = mix(col, thread_col, hem_stitch * 0.75);

	// Subtle chordwise panel seams + dark shadow of the two inner ash ribs shimmering through cloth
	float rib_trans = 1.0;
	for (int s = 0; s < 2; s++) {
		float sx = (s == 0) ? 0.333 : 0.667;
		float d_rib = abs(v_uv.x - sx);
		float rib_shade = 1.0 - smoothstep(0.006, 0.030, d_rib);
		rib_trans *= (1.0 - rib_shade * 0.72);
		col *= (1.0 - rib_shade * 0.10);
		float seam = 1.0 - smoothstep(0.004, 0.013, d_rib);
		col = mix(col, col * 0.76, seam * 0.50);
		float s_stitch = stitch_mask(v_uv, vec2(sx + 0.012, 0.17), vec2(sx + 0.012, 0.98), 0.007, 18.0);
		col = mix(col, thread_col, s_stitch * 0.60);
	}
	// Spar shadow right behind the leading edge
	float spar_shade = 1.0 - smoothstep(0.015, 0.055, v_uv.y);
	rib_trans *= (1.0 - spar_shade * 0.55);

	// Asymmetric older-linen stitched patches (2 on left wing, 3 on right wing)
	float st1 = 0.0;
	float st2 = 0.0;
	float st3 = 0.0;
	if (wing_side < 0.0) {
		float p1 = rect_patch(v_uv, vec2(0.24, 0.56), vec2(0.085, 0.14), st1);
		col = mix(col, patch_old * w_tex, p1 * 0.92);
		float p2 = rect_patch(v_uv, vec2(0.75, 0.37), vec2(0.075, 0.105), st2);
		col = mix(col, patch_dark * w_tex, p2 * 0.88);
	} else {
		float p1 = rect_patch(v_uv, vec2(0.46, 0.44), vec2(0.095, 0.125), st1);
		col = mix(col, patch_old * w_tex, p1 * 0.92);
		float p2 = rect_patch(v_uv, vec2(0.18, 0.72), vec2(0.070, 0.095), st2);
		col = mix(col, patch_dark * w_tex, p2 * 0.86);
		float p3 = rect_patch(v_uv, vec2(0.81, 0.52), vec2(0.055, 0.085), st3);
		col = mix(col, patch_old * 0.92 * w_tex, p3 * 0.88);
	}
	col = mix(col, thread_col, clamp(st1 + st2 + st3, 0.0, 1.0) * 0.78);

	// Light edge weathering along trailing margin (stays clean, no dark mud)
	float wear = smoothstep(0.74, 1.0, v_uv.y);
	col *= mix(1.0, 0.92, wear * (0.55 + 0.45 * w_luma));

	// Patches are double thickness, so slightly less sunlight shines through them.
	float patch_dim = 1.0 - 0.38 * clamp(st1 + st2 + st3, 0.0, 1.0);
	ALBEDO = col;
	ROUGHNESS = mix(0.88, 0.97, texture(weave_rough, uv_w).r);
	SPECULAR = 0.08;
	NORMAL_MAP = texture(weave_normal, uv_w).rgb;
	NORMAL_MAP_DEPTH = 0.38;
	// Warm sunlight pours through taut canvas; ribs and spar shimmer faintly dark through it.
	BACKLIGHT = col * vec3(0.92, 0.75, 0.46) * rib_trans * patch_dim;
}
