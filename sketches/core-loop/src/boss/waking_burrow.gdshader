shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec2 extent; // half width and length
uniform vec4 beat; // warning or discharge fraction, seconds since contact, live duration, energy

varying float dust;

void vertex() {
	dust = -1.0;
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (UV2.x != 0.0) {
		float age = beat.y - beat.z * UV.y / max(extent.y, 0.01);
		float seed = fract(UV.y * 1.236);
		dust = clamp(age / (0.32 + 0.36 * seed), 0.0, 1.0);
		float size = (0.55 + 1.25 * dust) * (0.65 + seed * 0.65);
		eye.xy += (UV2 * size + vec2(sign(UV.x) * seed, 1.4) * dust) * step(0.0, age) * (1.0 - step(1.0, dust));
	}
	POSITION = PROJECTION_MATRIX * eye;
}

void fragment() {
	if (dust >= 0.0) {
		float falloff = 1.0 - smoothstep(0.0, 1.0, dot(UV2, UV2));
		ALBEDO = mix(vec3(1.9, 0.65, 0.14), vec3(0.32, 0.23, 0.15), smoothstep(0.0, 0.45, dust));
		ALPHA = falloff * (1.0 - dust) * beat.w * 0.68;
	} else {
		float across = abs(UV.x);
		float along = UV.y;
		float edge = extent.x - across;
		float aa = max(fwidth(across) + fwidth(along), 0.03);
		float light = beat.w;
		if (beat.y < 0.0) {
			// A double rail and advancing arrowheads leave the pulse's circular hatch visible.
			float tooth = abs(mod(along + across * 0.82, 3.2) - 1.6);
			float arrow = 1.0 - smoothstep(0.24, 0.24 + aa, tooth);
			float rail = 1.0 - smoothstep(0.09, 0.09 + aa, abs(edge - 0.32));
			float front = extent.y * beat.x;
			float primed = 1.0 - smoothstep(front - 0.6, front + 0.6, along);
			float crest = 1.0 - smoothstep(0.2, 1.4, abs(front - along));
			float mark = max(rail, arrow * (0.35 + 0.65 * primed));
			vec3 hot = mix(vec3(1.0, 0.055, 0.012), vec3(1.0, 0.56, 0.08), crest);
			ALBEDO = mix(vec3(0.15, 0.016, 0.009), hot * (1.0 + light * crest), mark);
			ALPHA = step(0.0, edge) * (0.24 + 0.70 * mark);
		} else if (beat.y < beat.z) {
			// Both rails stay hot along the entire damaging footprint, even ahead of the crest.
			float lag = extent.y * beat.x - along - 0.34 * across;
			float lip = 1.0 - smoothstep(0.42, 1.0 + aa, abs(lag));
			float trail = smoothstep(-1.7, 0.0, lag) * (1.0 - smoothstep(0.0, 13.0, lag));
			float rail = 1.0 - smoothstep(0.12, 0.28 + aa, abs(edge - 0.32));
			ALBEDO = vec3(0.46, 0.021, 0.008) + light * (vec3(1.0, 0.22, 0.022) * (rail * 2.2 + trail * 1.8)
				+ vec3(5.0, 3.8, 1.6) * lip);
			ALPHA = step(0.0, edge) * (0.72 + 0.28 * max(rail, max(trail, lip)));
		} else {
			ALBEDO = vec3(0.0);
			ALPHA = 0.0;
		}
		if (beat.y >= 0.0) {
			float age = beat.y - beat.z * along / max(extent.y, 0.01);
			float cool = smoothstep(-0.035, 0.0, age) * (1.0 - smoothstep(beat.z, beat.z + 1.45, beat.y));
			float crack = UV.x + 0.46 * sin(along * 1.7) + 0.21 * sin(along * 6.3);
			float branch = abs(abs(crack) - mod(along, 3.2) * 0.85);
			float fault = min(abs(crack), branch + 0.16 * mod(along, 3.2));
			float split = 1.0 - smoothstep(0.075, 0.19 + aa, fault);
			float spill = (1.0 - smoothstep(0.0, extent.x + 2.8, across)) * (1.0 - smoothstep(0.08, 0.8, age));
			ALBEDO += vec3(1.0, 0.23, 0.026) * light * cool * (2.5 * split + spill);
			ALPHA = max(ALPHA, cool * max(0.88 * split, 0.73 * spill));
		}
	}
}
