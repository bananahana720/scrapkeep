shader_type spatial;
render_mode cull_disabled;
float coal(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}
float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(coal(i), coal(i+vec2(1,0)), f.x),
		mix(coal(i+vec2(0,1)), coal(i+vec2(1)), f.x), f.y);
}
void fragment() {
	vec2 p = vec2(UV.x * 2.6 - 1.3, UV.y);
	float dust = grain(p * 13.0);
	float scar = grain(p * vec2(3.5, 1.7));
	float sweep = grain(vec2(13.2, p.y * 0.44));
	float width = 0.04 + 1.05 * sweep + 0.56 * (scar - 0.5) + 0.28 * (dust - 0.5);
	float edge = abs(p.x + 0.25 * (grain(vec2(5.0, p.y * 0.9)) - 0.5));
	if (edge > min(1.23, width) || sweep + 0.22 * scar < 0.32) { discard; }
	float ash = smoothstep(0.05, 0.72, edge) * 0.54 + dust * 0.32;
	ALBEDO = mix(vec3(0.014, 0.015, 0.018), vec3(0.145, 0.148, 0.155), ash);
	ROUGHNESS = 1.0;
}
