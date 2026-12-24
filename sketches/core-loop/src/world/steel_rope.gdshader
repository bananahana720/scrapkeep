shader_type spatial;
render_mode cull_back;

// A twisted rope for cable rides. UV.x runs along it in metres, UV.y once round it with 0.25 on top.
// Far away it widens just enough to stay continuous, and the strand pattern fades out via fwidth so it never shimmers.
uniform vec3 steel : source_color = vec3(0.39, 0.41, 0.43);
uniform vec3 groove : source_color = vec3(0.11, 0.12, 0.14);
uniform vec3 wear : source_color = vec3(0.86, 0.81, 0.70);
uniform float radius_m = 0.065;
uniform float lay_m = 0.55;
uniform float strands = 6.0;
uniform float least_wide = 0.0014;
uniform float rope_rough = 0.46;
uniform float rope_metal = 0.45;
uniform float rope_spec = 0.50;
uniform float wear_rough = 0.66;
uniform float wear_strength = 0.82;
uniform float strand_relief = 0.58;

varying float along;

float worn(float x) {
	return 0.5 + 0.28 * sin(x * 1.7) + 0.22 * sin(x * 4.3 + 1.1);
}

void vertex() {
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * max(0.0, length(seen) * least_wide - radius_m);
	along = UV.x;
}

void fragment() {
	float turn = (along / lay_m + UV.y) * strands;
	float fine = 1.0 - smoothstep(0.25, 0.9, fwidth(turn));
	float ph = fract(turn);
	float seam = abs(ph - 0.5) * 2.0;
	float groove_k = smoothstep(0.42, 0.98, seam);
	vec3 strand_col = mix(steel * 1.08, groove, groove_k);
	// Micro-fibre variation along each laid strand keeps hemp and steel from reading flat up close.
	float grain = 0.92 + 0.08 * sin(along * 19.0 + UV.y * TAU * 3.0);
	vec3 body = mix(steel, strand_col * grain, fine);
	// Subtle pale rubbed ridge on top catches sky/shaft bounce even in dark caves, with zero emission.
	float top = 1.0 - smoothstep(0.08, 0.16, abs(UV.y - 0.25));
	float top_w = top * mix(0.50, 1.0, worn(along)) * wear_strength;
	ALBEDO = mix(body, wear, top_w);
	ROUGHNESS = mix(mix(rope_rough, min(rope_rough + 0.24, 0.98), groove_k * fine), wear_rough, top_w);
	METALLIC = rope_metal * (1.0 - 0.85 * top_w);
	SPECULAR = mix(rope_spec, 0.35, top_w);
	// Analytical helical strand normal perturbation up close, smoothly faded out by `fine` so far spans stay calm.
	if (fine > 0.01 && strand_relief > 0.0) {
		float slope = (0.5 - ph) * 2.0 * fine * strand_relief;
		vec2 grad_uv = normalize(vec2(1.0 / lay_m, 1.0 / max(TAU * radius_m, 0.05)));
		vec3 across = normalize(TANGENT * grad_uv.x - BINORMAL * grad_uv.y);
		NORMAL = normalize(NORMAL + across * slope);
	}
}
