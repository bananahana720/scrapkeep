shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;

// Decoupled combat glyph & chain-pip shader (vfx.gd).
// Draws inked comic shapes (charcoal keyline framing saturated class/event hues) with
// NB3 stepped alpha-erosion dissolution so hit bursts, slam rings, deflects and kill-chain
// pips pop cleanly over sunlit sandstone and dark basalt while rendering strictly beneath
// hostile telegraphs (render_priority < 39).
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 ink_colour : source_color = vec3(0.141, 0.165, 0.157);
uniform float alpha = 1.0;
uniform float heat = 0.0;
// 0 = UV-inked tapered comic spoke/ribbon (hit burst, star, cross, arc)
// 1 = Fresnel-inked 3D silhouette (ring, wave, diamond, chevron, pip)
// 2 = Alpha-erosion illustrated burst/mask (dissolves along erosion_mask with stepped two-tone ink rim)
// 3 = White weld at the seam between two touching hulls
uniform int mode = 0;
// Optional alpha-erosion hooks (backwards-compatible: unbound white texture + cutoff 0.0 keeps modes 0/1 identical).
uniform sampler2D erosion_mask : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float erosion_cutoff = 0.0;
uniform float erosion_rim = 0.14;
// 0 = R (smoke/dust), 1 = G (fracture/shatter/arc), 2 = B (spark/shockwave), 3 = A (wind/foam streak)
uniform int erosion_channel = 0;
uniform vec2 erosion_uv_scale = vec2(1.0, 1.0);
uniform vec2 erosion_uv_offset = vec2(0.0, 0.0);

float sample_erosion(vec2 uv) {
	vec4 s = texture(erosion_mask, uv * erosion_uv_scale + erosion_uv_offset);
	if (erosion_channel == 1) {
		return s.g;
	}
	if (erosion_channel == 2) {
		return s.b;
	}
	if (erosion_channel == 3) {
		return s.a;
	}
	return s.r;
}

#include "res://assets/shaders/horde_effects.gdshaderinc"
varying vec3 glyph_view;

void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	if (mode == 3) {
		// Pull the quad through the front skin along the eye ray. Scaling its
		// axes with depth keeps the contact at exactly the same screen point.
		float scale = 1.0 - min(0.25, 1.15 / max(0.01, -MODELVIEW_MATRIX[3].z));
		MODELVIEW_MATRIX[0].xyz *= scale;
		MODELVIEW_MATRIX[1].xyz *= scale;
		MODELVIEW_MATRIX[3].xyz *= scale;
	}
	glyph_view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 body = tint.rgb;
	float ink = 0.0;
	if (mode == 3) {
		vec2 p = UV * 2.0 - 1.0;
		vec2 q = abs(vec2(p.x + 0.18 * p.y, p.y - 0.18 * p.x));
		vec2 bevel = abs(vec2(q.x + q.y, q.x - q.y)) * 0.7071;
		float r = length(p);
		// Concentrated white-hot starburst core with chunky cardinal & diagonal
		// lobes (reads clearly at rolling speed instead of thin pale needles).
		float cardinal = min(q.x * 1.16 + 2.30 * q.y, q.y * 1.12 + 2.10 * q.x);
		float diagonal = min(bevel.x * 1.22 + 2.75 * bevel.y, bevel.y * 1.22 + 2.75 * bevel.x);
		float disc = 1.42 * r;
		float d = min(disc, min(cardinal, diagonal));
		if (d > 1.0) { discard; }
		float inner = 1.0 - smoothstep(0.36, 0.62, d);
		float flare = 1.0 - smoothstep(0.58, 0.84, d);
		// Electric cyan-ice corona + tight incandescent white-blue weld core separates
		// regular hits cleanly from orange floor strips and magenta-white kill bursts.
		vec3 corona = mix(vec3(0.14, 1.65, 2.95), tint.rgb * 1.4, 0.18);
		vec3 rim_hot = mix(corona, vec3(2.2, 4.3, 5.4), heat * 0.80);
		vec3 weld = mix(vec3(1.4, 2.6, 3.6), vec3(6.4, 6.8, 7.2), heat);
		body = mix(corona, rim_hot, flare);
		body = mix(body, weld, inner);
		ink = smoothstep(0.84, 0.95, d);
	} else if (mode == 0) {
		float across = abs(UV.x * 2.0 - 1.0);
		float along = abs(UV.y * 2.0 - 1.0);
		// Taper each spoke into a razor kinetic spearhead wedge toward both tips.
		float half_w = mix(0.88, 0.11, along);
		float aa = max(fwidth(across), 0.015);
		if (across > half_w) {
			discard;
		}
		float edge_d = half_w - across;
		float hub_mask = smoothstep(0.14, 0.30, along);
		// Crisp fwidth-guarded charcoal keyline framing both sides and spearhead tips.
		float side_ink = (1.0 - smoothstep(0.08, 0.22 + aa, edge_d)) * hub_mask;
		float tip_ink = smoothstep(0.82 - aa, 0.93, along);
		ink = max(side_ink, tip_ink);
		// Hard-stepped two-tone comic cel core (warm flash hub -> saturated vibrant spoke).
		float core_d = (1.0 - smoothstep(0.18, 0.48, along)) * (1.0 - smoothstep(half_w * 0.35, half_w * 0.72, across));
		float center_step = smoothstep(0.32 - aa, 0.44 + aa, core_d);
		vec3 deep_band = tint.rgb * 0.90;
		vec3 vibrant = min(tint.rgb * 1.32 + vec3(0.05), vec3(1.18));
		vec3 safe_hub = mix(deep_band, vibrant, smoothstep(0.14, 0.36, edge_d));
		safe_hub = mix(safe_hub, min(tint.rgb * 1.46 + vec3(0.30), vec3(1.20)), center_step * 0.72);
		body = mix(safe_hub, vec3(1.42, 1.37, 1.22), clamp(heat * (0.28 + 0.72 * center_step), 0.0, 1.0));
	} else if (mode == 2) {
		float mask = sample_erosion(UV);
		float aa = max(fwidth(mask), 0.014);
		float cut = clamp(erosion_cutoff, 0.0, 0.99);
		if (mask < cut) {
			discard;
		}
		float band = mask - cut;
		float rim_w = max(erosion_rim, 0.04);
		// Crisp comic ink contour outlining both outer boundary and interior erosion cutouts.
		ink = 1.0 - smoothstep(0.0, max(rim_w * 0.50, aa * 1.4), band);
		// True-linear stepped 3-band fiery NB3 gouache ramp (#E95938 -> #F16C44 -> #F9CA6F) inside #241D1D keyline!
		float mid_t = smoothstep(rim_w * 0.85 - aa * 0.5, rim_w * 1.15 + aa * 0.5, band);
		float core_t = smoothstep(rim_w * 1.85 - aa * 0.5, min(max(rim_w * 2.55, 0.36), 0.96) + aa * 0.5, band);
		float hot_t = smoothstep(rim_w * 3.05 - aa * 0.5, min(max(rim_w * 3.85, 0.58), 0.98) + aa * 0.5, band);
		vec3 outer_fire = mix(tint.rgb * vec3(0.85, 0.25, 0.10), vec3(0.815, 0.100, 0.040), 0.65);
		vec3 mid_fire = mix(tint.rgb * 0.95, vec3(0.880, 0.185, 0.058), 0.58);
		vec3 gold_core = mix(tint.rgb * 1.05, vec3(0.945, 0.585, 0.145), 0.68);
		body = mix(outer_fire, mid_fire, mid_t);
		body = mix(body, gold_core, core_t);
		body = mix(body, vec3(0.98, 0.86, 0.36), clamp(heat * 0.32 * hot_t, 0.0, 0.42));
	} else {
		float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
		float aa = max(fwidth(facing), 0.015);
		// Stepped two-tone cel silhouette + crisp charcoal Fresnel rim (pops over light sand & dark basalt).
		float cel_core = smoothstep(0.56 - aa, 0.66 + aa, facing);
		vec3 mid_col = min(tint.rgb * 1.14 + vec3(0.02), vec3(1.12));
		vec3 hi_col = min(tint.rgb * 1.32 + vec3(0.10), vec3(1.20));
		vec3 cel_body = mix(mid_col, hi_col, cel_core);
		body = mix(cel_body, vec3(1.36, 1.32, 1.20), clamp(heat * (0.35 + 0.65 * cel_core), 0.0, 1.0));
		ink = 1.0 - smoothstep(0.30 - aa, 0.46 + aa, facing);
	}
	if (mode != 2 && erosion_cutoff > 0.001) {
		float mask = sample_erosion(UV);
		float aa = max(fwidth(mask), 0.014);
		if (mask < erosion_cutoff) {
			discard;
		}
		float e_ink = 1.0 - smoothstep(0.0, max(erosion_rim * 0.48, aa * 1.4), mask - erosion_cutoff);
		ink = max(ink, e_ink);
	}
	ALBEDO = mix(body, ink_colour, ink * 0.96);
	ALPHA = clamp(alpha * (mode == 0 ? 1.22 : 1.0), 0.0, 0.96);
	if (mode != 2) {
		ALPHA *= horde_coverage(glyph_view, horde_ball_view);
	}
}
