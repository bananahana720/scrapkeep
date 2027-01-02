shader_type spatial;
render_mode cull_back, blend_mix, depth_draw_never, diffuse_burley, specular_schlick_ggx;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = max(fwidth(r), 0.015);
	float outer = 1.0 - smoothstep(0.94 - aa, 0.96 + aa, r);
	float bezel = smoothstep(0.76 - aa, 0.78 + aa, r) * (1.0 - smoothstep(0.92 - aa, 0.94 + aa, r));
	float cyan_ring = smoothstep(0.66 - aa, 0.69 + aa, r) * (1.0 - smoothstep(0.73 - aa, 0.76 + aa, r));
	float inner_ring = smoothstep(0.36 - aa, 0.39 + aa, r) * (1.0 - smoothstep(0.42 - aa, 0.45 + aa, r));
	float plate = 1.0 - smoothstep(0.74 - aa, 0.78 + aa, r);
	// Forward chevron notches pointing toward the next island (+Z -> UV.y < 0.5).
	float chev = smoothstep(0.08, 0.0, abs(abs(p.x) * 0.78 - (p.y + 0.16))) * step(0.18, r) * (1.0 - step(0.56, r)) * step(-0.22, p.y);
	vec3 iron = vec3(0.20, 0.19, 0.18);
	vec3 ochre_brass = vec3(0.68, 0.54, 0.30);
	vec3 linen_mark = vec3(0.78, 0.72, 0.58);
	vec3 col = mix(vec3(0.26, 0.23, 0.19), iron, bezel);
	col = mix(col, ochre_brass, max(inner_ring * 0.85, chev * 0.90));
	col = mix(col, linen_mark, cyan_ring * 0.85);
	ALBEDO = col;
	EMISSION = ochre_brass * max(inner_ring * 0.08, chev * 0.14);
	ROUGHNESS = mix(0.82, 0.52, max(bezel, cyan_ring));
	METALLIC = mix(0.18, 0.55, max(bezel, inner_ring));
	ALPHA = clamp(outer * max(max(plate * 0.62, bezel * 0.94), max(cyan_ring * 0.98, max(inner_ring * 0.88, chev * 0.90))), 0.0, 1.0);
}
