shader_type spatial;
render_mode cull_back;

// A twisted steel rope. UV.x runs along it in metres, UV.y once round it with 0.25 on top. Far away it is drawn as wide
// as the eye still sees it, so it never breaks into dots.
uniform vec3 steel : source_color = vec3(0.30, 0.31, 0.32);
uniform vec3 groove : source_color = vec3(0.09, 0.09, 0.10);
uniform vec3 wear : source_color = vec3(0.86, 0.79, 0.64);
uniform float radius_m = 0.06;
uniform float lay_m = 0.55;
uniform float strands = 6.0;
uniform float least_wide = 0.0011;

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
	float strand = abs(fract(turn) - 0.5) * 2.0;
	vec3 body = mix(steel, mix(steel, groove, smoothstep(0.45, 0.95, strand)), fine);
	float top = 1.0 - smoothstep(0.07, 0.13, abs(UV.y - 0.25));
	ALBEDO = mix(body, wear, top * mix(0.55, 1.0, worn(along)));
	ROUGHNESS = mix(0.5, 0.8, top);
	METALLIC = 0.35 * (1.0 - top);
	SPECULAR = 0.4;
}
