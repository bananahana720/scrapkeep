// The bank and the deck project into the same pool, even on a slanted spillway.
// A zero extent leaves dry surfaces out of the moving-light pass.
global uniform float water_flow_scale;
instance uniform vec4 water_bounds = vec4(0.0); // centre and half extents in metres
instance uniform vec4 water_plane = vec4(0.0); // channel direction, level, deck half-length
uniform sampler2D riverbed : repeat_enable, filter_linear_mipmap_anisotropic;

float reflected_reach(vec3 p) {
	vec2 relative = p.xz - water_bounds.xy;
	vec2 q = vec2(dot(relative, vec2(water_plane.y, -water_plane.x)), dot(relative, water_plane.xy)) / water_bounds.zw;
	q.x -= (0.17 * sin(4.3 * q.y - 0.46) + 0.12 * q.y) * (1.0 - q.x * q.x);
	q.y += 0.12 * sin(4.5 * q.x + 0.57) * (1.0 - q.y * q.y);
	return 1.0 - smoothstep(0.83, 1.25, length(q * (0.77 + 0.23 * abs(q))));
}

float ripple_light(vec3 p, vec2 ripple, float time) {
	vec2 bed = p.xz + p.y * vec2(0.33, -0.39);
	vec2 uv = bed.yx * 0.054 + 0.057 * ripple + time * vec2(0.021, -0.027);
	float sun = texture(riverbed, uv).g;
	float second = texture(riverbed, bed * 0.093 + ripple * 0.026).g;
	return smoothstep(0.40, 0.89, sun + 0.54 * second);
}
