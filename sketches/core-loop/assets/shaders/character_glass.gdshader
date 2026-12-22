shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_back, shadows_disabled;

// The near side of a thick dome: clear to look through, a skin of sky at a flat angle, green where the
// eye runs along inside the glass, scratches from years of rolling, dirt that has collected at the belt.
// UV.x runs round the dome, UV.y from the belt to the crown.
#include "res://assets/shaders/character_surface.gdshaderinc"

uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 dust : source_color = vec3(0.70, 0.52, 0.36);
uniform vec3 body : source_color = vec3(0.30, 0.46, 0.41);

float scratches(vec2 p, float turn, float seed) {
	float c = cos(turn), s = sin(turn);
	p = mat2(vec2(c, s), vec2(-s, c)) * p;
	vec2 cell = floor(p * vec2(9.0, 1.3) + seed);
	vec2 q = fract(p * vec2(9.0, 1.3) + seed) - 0.5;
	vec2 r = chr_hash2(cell + seed);
	float bow = (r.x - 0.5) * 0.7 + q.y * (r.y - 0.5) * 0.5 + q.y * q.y * (r.x - 0.5) * 0.6;
	float w = max(fwidth(q.x), 0.008);
	return step(0.66, chr_hash(cell + seed + 3.3)) * (1.0 - smoothstep(0.0, w * 1.5, abs(q.x - bow))) * smoothstep(0.5, 0.2, abs(q.y)) * min(1.0, 0.012 / w);
}

// Two bent windows of sky, one high on the shoulder and a small one low on the other side.
float windows(vec2 n) {
	float out_ = length(n);
	float turn = atan(n.y, n.x);
	float high = smoothstep(0.045, 0.030, abs(out_ - 0.80)) * smoothstep(0.42, 0.34, abs(turn - 2.25));
	float low = smoothstep(0.022, 0.012, abs(out_ - 0.86)) * smoothstep(0.24, 0.18, abs(turn + 0.65));
	return high + low * 0.6;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// Straight ahead there is nothing between the eye and the pilot; the glass shows where it curves away.
	float curve = smoothstep(0.72, 0.34, facing);
	vec3 d = texture(detail, UV * vec2(5.0, 1.4)).rgb;
	vec2 p = vec2(UV.x * 6.28, UV.y * 1.5);
	float lines = scratches(p, 0.3, 1.0) + scratches(p, 1.2, 5.0) + scratches(p, 2.3, 9.0);
	float dirt = smoothstep(0.20, 0.0, UV.y + (d.g - 0.5) * 0.16) * 0.34 + smoothstep(0.60, 0.95, d.b) * 0.02 * curve;
	float inside = smoothstep(0.24, 0.03, facing);
	float pane = windows(NORMAL.xy);
	ALPHA = clamp(dirt + inside * 0.62 + pane * 0.10, 0.0, 0.9);
	ALBEDO = dust * dirt + body * inside * 0.62 + vec3(0.75) * lines * 0.12 * curve + vec3(0.80, 0.90, 0.92) * pane * 0.42;
	ROUGHNESS = 0.035 + 0.22 * smoothstep(0.55, 0.8, d.g) * dirt + lines * 0.2 * curve;
	SPECULAR = 0.42 * curve;
	METALLIC = 0.0;
	PREMUL_ALPHA_FACTOR = 1.0;
}
