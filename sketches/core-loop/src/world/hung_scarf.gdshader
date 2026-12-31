shader_type spatial;
render_mode cull_disabled, diffuse_burley, world_vertex_coords;

// A scarf knotted round a post. It hangs from the knot by the world's own down, also when the post has fallen over, and what is
// longer than the way to the floor lies on the floor. UV.x runs from the knot (0) to the torn end (1), UV.y across the cloth.
// UV2.x is how far the point is from the knot in metres, UV2.y how far the wind lifts this end: 1 the long one, less the short one.
uniform vec3 cloth : source_color;
uniform vec3 stripe : source_color;
uniform float sway = 1.0;
uniform float floor_y = -1000.0;
// Where the wind blows to.
uniform vec3 wind = vec3(0.0, 0.0, 1.0);

varying float fold;

const int STEPS = 10;

// How far the cloth leans from straight down, in radians, so many metres from the knot.
float lean(float along, float lift) {
	float free = smoothstep(0.0, 1.6, along);
	return lift * (0.15 + 0.85 * free) + free * sway * (sin(along * 2.1 - TIME * 3.1) * 0.30 + sin(along * 3.9 - TIME * 5.3) * 0.12);
}

void vertex() {
	vec3 knot = MODEL_MATRIX[3].xyz;
	vec3 across = normalize(cross(vec3(0.0, 1.0, 0.0), wind));
	vec2 at = vec2(0.0);
	float part = UV2.x / float(STEPS);
	float turn = 0.0;
	for (int i = 0; i < STEPS; i++) {
		turn = lean((float(i) + 0.5) * part, UV2.y);
		at += vec2(sin(turn), -cos(turn)) * part;
	}
	fold = sin(UV.y * 9.0 + UV2.x * 1.3 - TIME * 1.7 * sway) * 0.05 * smoothstep(0.0, 0.6, UV2.x);
	vec3 face = wind * cos(turn) + vec3(0.0, sin(turn), 0.0);
	vec3 place = knot + wind * at.x + vec3(0.0, at.y, 0.0) + across * CUSTOM0.x + face * (fold + 0.2);
	VERTEX = vec3(place.x, max(place.y, floor_y + 0.06 + fold * 0.5), place.z);
	NORMAL = normalize(face + across * cos(UV.y * 9.0 + UV2.x * 1.3 - TIME * 1.7 * sway) * 0.35);
}

void fragment() {
	// Two worn stripes along the cloth and a fringe at its torn ends.
	if (UV.x > 0.92 && fract(UV.y * 15.0) < 0.42) { discard; }
	float off = abs(UV.y - 0.5);
	float soft = max(fwidth(UV.y), 0.01);
	float band = smoothstep(0.20 - soft, 0.20 + soft, off) * (1.0 - smoothstep(0.34 - soft, 0.34 + soft, off));
	float thread = sin(UV2.x * 190.0) * sin(UV.y * 130.0) * 0.05 * (1.0 - smoothstep(0.2, 0.8, fwidth(UV2.x * 30.0)));
	vec3 faded = mix(cloth, vec3(dot(cloth, vec3(0.3, 0.6, 0.1))) * 1.3, 0.3 * UV.x);
	vec3 colour = mix(faded, stripe, band * (0.8 - 0.3 * UV.x)) * (1.0 + thread + fold * 3.0);
	ALBEDO = colour;
	BACKLIGHT = colour * 0.2;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
