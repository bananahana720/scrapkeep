shader_type spatial;
// A flat sign that always faces the picture: a drop, or a flame with a tongue cut out of it. Told apart by shape alone.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float flame = 0.0;
uniform float shown = 1.0;
uniform vec3 body : source_color = vec3(0.96, 0.90, 0.78);
uniform vec3 rim : source_color = vec3(0.10, 0.08, 0.10);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

// A round foot that runs up into a point, bent by `lean` on its way.
float tear(vec2 p, float radius, float high, float lean) {
	p.x -= lean * max(0.0, p.y) * max(0.0, p.y);
	float k = clamp(p.y / high, 0.0, 1.0);
	float wide = p.y < 0.0 ? sqrt(max(0.0, radius * radius - p.y * p.y)) : radius * (1.0 - k) * (1.0 + 0.55 * k);
	float side = abs(p.x) - wide;
	return max(side, max(-p.y - radius, p.y - high));
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0;
	float drop = tear(p + vec2(0.0, 0.30), 0.50, 1.05, 0.0);
	float fire = tear(p + vec2(0.0, 0.38), 0.48, 1.20, 0.22);
	fire = min(fire, tear(p + vec2(0.36, 0.30), 0.26, 0.72, -0.30));
	fire = min(fire, tear(p - vec2(0.36, -0.34), 0.24, 0.62, 0.35));
	fire = max(fire, -tear(p + vec2(0.02, 0.62), 0.17, 0.52, 0.2));
	float d = mix(drop, fire, step(0.5, flame));
	if (d > 0.09 || shown < fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453)) {
		discard;
	}
	ALBEDO = d > 0.0 ? rim : body;
}
