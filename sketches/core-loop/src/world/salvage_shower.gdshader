shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float age = 0.;
instance uniform float along = 0.;
instance uniform float opacity = 1.;
varying float fade;
varying vec3 heat;

vec3 trajectory(vec3 speed, float t) {
	return speed * t - vec3(0., 17. * t * t, 0.);
}

void vertex() {
	float n = UV2.x;
	bool jet = UV2.y > 0.5;
	float angle = n * 24.0;
	float seed = fract(n * 7.713 + .296);
	float across = n * 2. - .9;
	float speed = jet ? 1. : .42 + .55 * seed;
	vec3 v = vec3(cos(angle) * 9., 8. + seed * 8., sin(angle) * 9.);
	if (abs(along) > 0.5) {
		v.x = jet ? across * 9.0 : v.x;
		v.y = 3.5 + seed * 11.;
		v.z = -along * (10. + 12. * fract(n * 3.653));
	}
	v *= speed;
	float clock = age - seed * .28;
	float t = max(0., clock - (1. - UV.x) * (jet ? .26 : .028));
	vec3 at = trajectory(v, t);
	vec3 tangent = normalize(v - vec3(0., 34. * t, 0.));
	vec3 view = -(MODELVIEW_MATRIX * vec4(at, 1.)).xyz;
	vec3 side = normalize(cross(tangent, transpose(mat3(MODELVIEW_MATRIX)) * view));
	float width = jet ? .12 * (.09 + .91 * UV.x) : .06 + .06 * seed;
	VERTEX = at + side * UV.y * width;
	fade = smoothstep(0., .055, clock) * (1. - smoothstep(.66, 1.31, clock));
	heat = seed < .23 ? vec3(.21, .99, .88) : mix(vec3(1., .26, .03), vec3(1., .84, .26), seed);
}

void fragment() {
	float rim = 1. - abs(UV.y);
	float head = smoothstep(.82, 1., UV.x);
	float tail = UV2.y > 0.5 ? UV.x : sin(UV.x * PI);
	ALBEDO = heat * (1.6 + 2. * head) + vec3(.88, .74, .32) * rim * head;
	ALPHA = opacity * fade * tail * smoothstep(0., .42, rim);
}
