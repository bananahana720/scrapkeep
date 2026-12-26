shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
uniform vec2 inner;
uniform vec2 outer;
// The drawn floor lies up to this far over the ground that the box stands on: the shadow is drawn as if it were so much nearer.
const float NEARER_M = 0.5;

void vertex() {
	vec4 seen = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	seen.xyz *= 1.0 - NEARER_M / max(length(seen.xyz), 1.0);
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	vec2 at = abs(UV * 2.0 - 1.0) * outer;
	float off = length(max(at - inner, vec2(0.0))) / (outer.x - inner.x);
	ALBEDO = vec3(0.02, 0.013, 0.01);
	ALPHA = 0.8 * pow(1.0 - clamp(off, 0.0, 1.0), 1.7);
}
