shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert_wrap;

// Loose cloth and paper that a dust devil carries round. VERTEX.xz is a point of a scrap, VERTEX.y its place in
// the climb, UV2 its angle and how far out it flies, COLOR its colour.
uniform float radius = 20.0;
uniform float height = 26.0;
uniform float rate = 1.0;
// Tiring air (src/world/rising_air.gd): smaller scraps, and this many seconds behind.
uniform float shown = 1.0;
uniform float lag_s = 0.0;

mat3 turned(vec3 a) {
	vec3 s = sin(a);
	vec3 c = cos(a);
	return mat3(vec3(c.y, 0.0, -s.y), vec3(0.0, 1.0, 0.0), vec3(s.y, 0.0, c.y))
			* mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c.x, s.x), vec3(0.0, -s.x, c.x))
			* mat3(vec3(c.z, s.z, 0.0), vec3(-s.z, c.z, 0.0), vec3(0.0, 0.0, 1.0));
}

void vertex() {
	float t = (TIME - lag_s) * rate;
	float seed = UV2.x;
	float h = fract(VERTEX.y + t * 0.035);
	float angle = seed + t * (0.7 + 0.35 * UV2.y) + h * 3.0;
	float ring = radius * mix(0.3, 0.86, UV2.y) * (0.92 + 0.08 * sin(t * 0.9 + seed * 3.0));
	mat3 turn = turned(vec3(seed * 7.0 + t * 2.1, seed * 3.0 + t * 1.3, seed * 5.0 + t * 0.9));
	// The sheet bellies in the wind, and it grows and shrinks at the ends of its climb.
	vec3 sheet = vec3(VERTEX.x, 0.22 * sin(VERTEX.x * 3.2 + t * 5.0 + seed), VERTEX.z);
	float size = smoothstep(0.0, 0.04, h) * (1.0 - smoothstep(0.9, 1.0, h)) * shown;
	NORMAL = turn * normalize(vec3(-0.7 * cos(VERTEX.x * 3.2 + t * 5.0 + seed), 1.0, 0.0));
	VERTEX = vec3(cos(angle) * ring, 1.2 + h * height, sin(angle) * ring) + turn * sheet * size;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
