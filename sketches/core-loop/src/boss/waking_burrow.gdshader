shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec2 extent; // half width and length
uniform vec4 beat; // warning or discharge fraction, seconds since contact, live duration, energy

varying float dust;
#include "res://assets/shaders/horde_effects.gdshaderinc"
varying vec3 plume_eye;

void vertex() {
	dust = -1.0;
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (UV2.x != 0.0) {
		float age = beat.y - beat.z * UV.y / max(extent.y, 0.01);
		float seed = fract(UV.y * 1.236);
		dust = clamp(age / (0.38 + 0.42 * seed), 0.0, 1.0);
		float plume = sin(dust * 3.14159265);
		float size = (0.78 + 1.85 * dust) * (0.72 + seed * 0.70);
		eye.xy += (UV2 * size + vec2(sign(UV.x) * (0.55 + seed * 1.35), 2.15 * plume) * dust)
			* step(0.0, age) * (1.0 - step(1.0, dust));
	}
	plume_eye = eye.xyz;
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * eye;
}

void fragment() {
	if (dust >= 0.0) {
		float r2 = dot(UV2, UV2);
		float falloff = pow(max(0.0, 1.0 - smoothstep(0.0, 1.0, r2)), 1.35);
		vec3 core_col = vec3(3.4, 1.65, 0.42);
		vec3 ember_col = vec3(1.55, 0.46, 0.09);
		vec3 smoke_col = vec3(0.18, 0.14, 0.13);
		vec3 plume_col = mix(core_col, ember_col, smoothstep(0.0, 0.25, dust));
		plume_col = mix(plume_col, smoke_col, smoothstep(0.22, 0.62, dust));
		ALBEDO = plume_col;
		ALPHA = friendly_coverage(plume_eye, horde_ball_view) * falloff * (1.0 - smoothstep(0.58, 1.0, dust)) * beat.w * 0.88;
	} else {
		float across = abs(UV.x);
		float along = UV.y;
		float edge = extent.x - across;
		float aa = max(fwidth(across) + fwidth(along), 0.03);
		float light = beat.w;
		float in_lane = smoothstep(-0.08, 0.08 + aa, edge);
		// Shared branching fissure coordinates so crack & lightning veins line up across phases.
		float warp = 0.44 * sin(along * 1.55) + 0.22 * sin(along * 5.8 + UV.x * 1.9);
		float spine = abs(UV.x + warp);
		float fork_pos = abs(abs(UV.x + warp * 0.72) - mod(along, 3.0) * 0.82);
		float vein_main = 1.0 - smoothstep(0.06, 0.24 + aa, spine);
		float vein_fork = 1.0 - smoothstep(0.04, 0.16 + aa, fork_pos + 0.12 * mod(along, 3.0));
		float vein = max(vein_main, vein_fork * 0.85);
		if (beat.y < 0.0) {
			// Warning state: translucent recessed channel with crisp electric-amber rails & advancing chevrons.
			// Clearly distinct from the blazing discharge wavefront (never a flat red carpet).
			float tooth = abs(mod(along + across * 0.85, 3.0) - 1.5);
			float arrow = 1.0 - smoothstep(0.16, 0.16 + aa, tooth);
			float rail = 1.0 - smoothstep(0.065, 0.095 + aa, abs(edge - 0.18));
			float front = extent.y * beat.x;
			float primed = 1.0 - smoothstep(front - 0.8, front + 0.6, along);
			float crest = 1.0 - smoothstep(0.15, 1.8, abs(front - along));
			float charge_edge = smoothstep(0.62, 1.0, beat.x);
			vec3 rail_col = mix(vec3(0.32, 0.86, 0.96), vec3(1.0, 0.56, 0.14), charge_edge);
			vec3 mark_col = mix(rail_col, vec3(1.0, 0.88, 0.45), crest * (0.55 + 0.45 * charge_edge));
			float mark = max(rail * 0.95, arrow * (0.28 + 0.58 * primed));
			ALBEDO = mix(vec3(0.04, 0.05, 0.065), mark_col * (1.05 + light * (0.85 * crest + 0.35 * charge_edge)), mark);
			ALPHA = in_lane * (0.14 + 0.72 * mark);
		} else if (beat.y < beat.z) {
			// Active discharge: blazing white-gold wavefront ripping down a dark scorched fissure
			// with additive light spill flooding across adjacent cast-steel deck plates.
			float front_pos = extent.y * beat.x;
			float lag = front_pos - along - 0.28 * across;
			float shock_arc = 1.0 - smoothstep(0.0, 1.15 + aa, abs(lag));
			float pre_arc = 1.0 - smoothstep(0.0, 0.55 + aa, abs(lag + 1.05));
			float wake = smoothstep(-1.4, 0.2, lag) * (1.0 - smoothstep(0.2, 14.5, lag));
			float rail = 1.0 - smoothstep(0.05, 0.16 + aa, abs(edge - 0.16));
			float origin_flash = (1.0 - smoothstep(0.0, 6.2, length(vec2(UV.x * 0.85, along)))) * (1.0 - smoothstep(0.0, 0.62, beat.x));
			float spill = (1.0 - smoothstep(extent.x * 0.45, extent.x + 2.8, across))
				* (0.28 + 0.72 * wake + 0.65 * shock_arc);
			float core_fill = in_lane * (0.24 * wake + 0.68 * vein * (0.45 + 0.55 * wake) + 0.90 * shock_arc);
			vec3 scorched = vec3(0.08, 0.025, 0.015);
			vec3 hot_vein = mix(vec3(1.0, 0.22, 0.025), vec3(1.0, 0.68, 0.14), vein_main);
			vec3 crest_glow = vec3(5.2, 3.9, 1.85) * shock_arc + vec3(0.45, 1.65, 2.45) * pre_arc * 0.75;
			vec3 impact_bloom = vec3(2.8, 1.35, 0.42) * origin_flash;
			ALBEDO = scorched * in_lane + light * (
				hot_vein * (vein * (1.65 + 1.75 * wake) + rail * 0.85)
				+ vec3(1.35, 0.36, 0.05) * spill * 0.82
				+ crest_glow
				+ impact_bloom
			);
			float a_lane = in_lane * clamp(0.16 + 0.80 * max(rail * 0.55, max(core_fill, shock_arc)), 0.0, 0.96);
			float a_spill = clamp(spill * 0.54 + origin_flash * 0.58, 0.0, 0.78);
			ALPHA = max(a_lane, a_spill);
		} else {
			ALBEDO = vec3(0.0);
			ALPHA = 0.0;
		}
		if (beat.y >= 0.0) {
			// Lingering branching molten fissures with a soft dark scorch trench & ember halo hugging the deck.
			float age = beat.y - beat.z * along / max(extent.y, 0.01);
			float cool = smoothstep(-0.035, 0.0, age) * (1.0 - smoothstep(beat.z, beat.z + 1.45, beat.y));
			float scorch = (1.0 - smoothstep(0.0, extent.x + 1.4, across)) * (1.0 - smoothstep(0.0, 1.1, age));
			float spill_cool = (1.0 - smoothstep(0.0, extent.x + 3.2, across)) * (1.0 - smoothstep(0.06, 0.95, age));
			float hot_core = 1.0 - smoothstep(0.0, 0.09 + aa, spine);
			vec3 cool_col = mix(vec3(0.95, 0.22, 0.04), vec3(1.0, 0.68, 0.18), vein_main * (1.0 - smoothstep(0.0, 0.85, age)));
			vec3 core_col = vec3(2.8, 2.2, 1.35) * hot_core * (1.0 - smoothstep(0.0, 0.55, age));
			vec3 soot = vec3(0.05, 0.035, 0.03) * scorch * 0.55;
			ALBEDO += soot + (cool_col * (2.0 * vein + 0.58 * spill_cool) + core_col) * light * cool;
			ALPHA = max(ALPHA, cool * max(0.86 * vein, max(0.45 * scorch, 0.52 * spill_cool)));
		}
	}
}
