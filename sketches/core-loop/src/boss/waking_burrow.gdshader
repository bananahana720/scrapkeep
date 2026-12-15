shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec2 extent; // half width and length
uniform vec4 beat; // warning fraction, seconds since contact, live duration, energy

void fragment() {
	float across = abs(UV.x);
	float along = UV.y;
	float edge = extent.x - across;
	float aa = max(fwidth(across) + fwidth(along), 0.03);
	float light = beat.w;
	if (beat.y < beat.z) {
		// A double rail and advancing arrowheads leave the pulse's circular hatch visible.
		float tooth = abs(mod(along + across * 0.82, 3.2) - 1.6);
		float arrow = 1.0 - smoothstep(0.24, 0.24 + aa, tooth);
		float rail = 1.0 - smoothstep(0.09, 0.09 + aa, abs(edge - 0.32));
		float front = extent.y * beat.x;
		float primed = 1.0 - smoothstep(front - 0.6, front + 0.6, along);
		float crest = 1.0 - smoothstep(0.2, 1.4, abs(front - along));
		float live = step(0.0, beat.y);
		float mark = max(rail, arrow * (0.35 + 0.65 * primed));
		vec3 hot = mix(vec3(1.0, 0.055, 0.012), vec3(1.0, 0.56, 0.08), max(crest, live));
		ALBEDO = mix(vec3(0.15, 0.016, 0.009), hot * (1.0 + light * (crest + live)), mark);
		ALPHA = step(0.0, edge) * (0.24 + 0.70 * mark);
	} else {
		ALBEDO = vec3(0.0);
		ALPHA = 0.0;
	}
	if (beat.y >= 0.0) {
		float cool = 1.0 - smoothstep(beat.z, beat.z + 1.45, beat.y);
		float crack = UV.x + 0.46 * sin(along * 1.7) + 0.21 * sin(along * 6.3);
		float branch = abs(abs(crack) - mod(along, 3.2) * 0.85);
		float fault = min(abs(crack), branch + 0.16 * mod(along, 3.2));
		float split = 1.0 - smoothstep(0.075, 0.19 + aa, fault);
		float spill = (1.0 - smoothstep(0.0, extent.x + 2.8, across)) * (1.0 - smoothstep(0.24, 1.55, beat.y));
		ALBEDO += vec3(1.0, 0.23, 0.026) * light * cool * (2.5 * split + spill);
		ALPHA = max(ALPHA, cool * max(0.88 * split, 0.73 * spill));
	}
}
