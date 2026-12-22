shader_type spatial;
render_mode cull_disabled, depth_draw_never, diffuse_burley;

// Dye that ran out of a vat over a deck. UV is metres across and along the way it ran.
uniform vec3 dye : source_color = vec3(0.9, 0.4, 0.2);
uniform vec2 size = vec2(9.0, 40.0);
uniform float run : hint_range(0.0, 1.0) = 1.0;
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	return mix(mix(hash(i), hash(floor(i + vec2(1.5, 0.5))), f.x), mix(hash(floor(i + vec2(0.5, 1.5))), hash(floor(i + 1.5)), f.x), f.y);
}

void fragment() {
	vec2 p = UV + vec2(seed * 3.1, 0.0);
	float share = UV.y / size.y;
	// Fingers: every strand runs its own length, the middle ones furthest.
	float mid = abs(UV.x) / (size.x * 0.5);
	float finger = mix(0.62, 1.0, soft(vec2(p.x * 0.95, seed))) * mix(1.0, 0.72, mid * mid);
	float tip = finger * run * 0.99;
	float to_tip = (tip - share) * size.y;
	float side = size.x * 0.5 * (0.80 + 0.2 * soft(vec2(UV.y * 0.23, seed + 7.0)) - 0.22 * soft(vec2(UV.y * 0.9, seed + 3.0)));
	side *= smoothstep(-0.02, 0.09, share) * 0.55 + 0.45;
	float to_side = side - abs(UV.x);
	float d = min(to_side, min(to_tip, UV.y + 0.2));
	float px = max(fwidth(d), 0.001);
	float body = smoothstep(-px, px, d);
	// A dark dried rim, and streaks that point the way it ran.
	float rim = 1.0 - smoothstep(0.12, 0.55, d);
	float streak = smoothstep(0.52, 0.80, soft(vec2(p.x * 2.6, UV.y * 0.11 - run * 2.0)));
	vec3 c = dye * mix(0.80, 1.0, soft(p * 0.35));
	c = mix(c, dye * 0.42, rim * 0.85);
	c = mix(c, mix(dye, vec3(1.0), 0.42), streak * 0.55 * (1.0 - rim));
	ALBEDO = c;
	ROUGHNESS = mix(0.16, 0.6, rim);
	SPECULAR = 0.6;
	EMISSION = c * 0.12;
	ALPHA = body * 0.93;
}
