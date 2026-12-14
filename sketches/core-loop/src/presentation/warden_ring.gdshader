shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 ring; // remaining plates, charge, open, comfort-adjusted strength

void fragment() {
	float inset = abs(UV.x - 0.5);
	float rim = 1.0 - smoothstep(0.0, 1.0, abs(UV.y));
	float fade = (1.0 - smoothstep(0.32, 0.5, inset)) * (1.0 - step(ring.x, UV2.x));
	vec3 heat = mix(vec3(0.26, 0.50, 0.62), vec3(1.0, 0.17, 0.04), ring.y);
	vec3 light = mix(heat, vec3(0.14, 0.96, 0.63), ring.z);
	// Each intact arc grows an inward-facing pair of teeth while the socket is open.
	float v = UV.y + 0.49;
	float tooth = abs(v - inset * 2.9);
	float point = 1.0 - smoothstep(0.045, 0.08, tooth);
	point *= 1.0 - smoothstep(0.12, 0.15, inset);
	float glow = rim * (0.22 + 0.25 * ring.y + 0.15 * ring.z);
	ALBEDO = light * (glow + 1.65 * point * ring.z);
	ALPHA = fade * ring.w;
}
