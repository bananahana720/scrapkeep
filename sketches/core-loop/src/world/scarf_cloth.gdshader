shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// A long torn scarf that streams from a mast. UV.x runs from the knot (0) to the torn end (1), UV.y across it.
// UV2.x is how far the point is from the knot in metres, so that the wave has the same length on both tails.
uniform vec3 cloth : source_color;
uniform vec3 band : source_color;
uniform float sway = 1.0;
varying float fold;

float wave(float along, float across) {
	return sin(along * 1.9 - TIME * 3.4 + across * 0.7) * 0.34 + sin(along * 3.7 - TIME * 5.3 + across * 2.1) * 0.11;
}

void vertex() {
	float free = smoothstep(0.0, 2.2, UV2.x);
	float here = wave(UV2.x, UV.y) * free * sway;
	float ahead = wave(UV2.x + 0.1, UV.y) * smoothstep(0.0, 2.2, UV2.x + 0.1) * sway;
	fold = here;
	VERTEX.z += here;
	VERTEX.y += (sin(TIME * 1.3 + UV2.x * 0.8) * 0.12 * free - 0.02 * UV2.x * UV2.x) * sway;
	NORMAL = normalize(vec3(-(ahead - here) / 0.1, 0.0, 1.0));
}

void fragment() {
	// Two stripes along the cloth and a fringe at its torn ends, as on a knitted scarf: stripes across it look like a warning.
	if (UV.x > 0.93 && fract(UV.y * 26.0) < 0.42) { discard; }
	float off = abs(UV.y - 0.5);
	float soft = max(fwidth(UV.y), 0.01);
	float stripe = smoothstep(0.17 - soft, 0.17 + soft, off) * (1.0 - smoothstep(0.33 - soft, 0.33 + soft, off));
	float thread = sin(UV2.x * 190.0) * sin(UV.y * 260.0) * 0.04 * (1.0 - smoothstep(0.2, 0.8, fwidth(UV2.x * 30.0)));
	vec3 faded = mix(cloth, vec3(dot(cloth, vec3(0.3, 0.6, 0.1))) * 1.15, 0.25 * UV.x);
	vec3 colour = mix(faded, band, stripe * (0.85 - 0.4 * UV.x)) * (1.0 + thread + fold * 0.25);
	ALBEDO = colour;
	BACKLIGHT = colour * 0.2;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
