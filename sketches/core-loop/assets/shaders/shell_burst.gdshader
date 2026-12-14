shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float phase = 0.0;
instance uniform float power = 1.0;
instance uniform bool dust = false;
instance uniform float opacity = 1.0;
instance uniform float heat = 1.0;
varying flat float age;
varying flat float seed;
varying flat float family;
varying flat float fade;

void vertex() {
	float i = UV2.x;
	seed = UV2.y;
	float angle = i * 2.39996 + 0.17 * seed;
	vec2 ray = vec2(cos(angle), sin(angle));
	vec2 across = vec2(-ray.y, ray.x);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 centre = origin;
	vec2 card = VERTEX.xy;
	family = i < (dust ? 9.0 : 6.0) ? 0.0 : (i < 19.0 && !dust ? 1.0 : 2.0);
	age = clamp(phase / mix(family == 1.0 ? 0.44 : 0.75, family == 1.0 ? 0.72 : 1.0, seed), 0.0, 1.0);
	float spread = age * (2.0 - age);
	float end = 1.0 - smoothstep(0.52, 1.0, age);
	if (dust) {
		float radius = 0.20 + spread * (0.80 + seed * 0.82);
		float rise = family == 0.0 ? 0.17 + spread * 0.26 : 0.09 + 2.6 * age * (1.0 - age) * seed;
		centre += vec3(ray.x * radius, rise, ray.y * radius) * power;
	} else {
		float radius = family == 0.0 ? 0.23 + spread * 1.05 : 0.45 + spread * (1.55 + seed * 1.25);
		centre += (right * ray.x + up * ray.y) * radius * power;
		centre += INV_VIEW_MATRIX[2].xyz * (seed - 0.4) * power;
	}
	if (family == 0.0) {
		card *= vec2(1.0, dust ? 0.67 : 1.0) * (0.52 + 0.32 * seed + spread * 0.65);
	} else if (family == 1.0) {
		card = across * card.x * (0.22 + 0.19 * seed) + ray * card.y * (1.65 - 0.96 * age);
	} else {
		float turn = angle + age * 7.0;
		vec2 axis = vec2(cos(turn), sin(turn));
		card = (axis * card.x + vec2(-axis.y, axis.x) * card.y * 0.68) * (0.10 + seed * 0.26);
	}
	centre += (right * card.x + up * card.y) * power * end;
	fade = end * opacity * smoothstep(2.5, 5.25, distance(CAMERA_POSITION_WORLD, origin));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(centre, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 ink = vec3(0.032, 0.022, 0.029);
	vec3 hot = mix(vec3(0.94, 0.36, 0.08), vec3(3.2, 2.1, 0.92), heat);
	vec3 color;
	float alpha = fade;
	if (family < 0.5) {
		// Three overlapping lobes with a hard lower shadow and a sunlit crest.
		float d = min(length(p + vec2(0.42, 0.13)) - 0.51, length(p - vec2(0.41, -0.04)) - 0.55);
		d = min(d, length(p - vec2(0.05, 0.22)) - 0.64);
		if (d > 0.0) { discard; }
		vec3 shade = dust ? vec3(0.30, 0.17, 0.105) : vec3(0.086, 0.054, 0.075);
		vec3 light = dust ? vec3(0.82, 0.58, 0.34) : vec3(0.42, 0.31, 0.28);
		color = mix(shade, light, smoothstep(-0.10, 0.0, p.y + 0.31 * p.x));
		color = mix(color, ink, smoothstep(-0.16, -0.06, d) * 0.86);
		if (!dust) { color = mix(color, hot, (1.0 - smoothstep(0.0, 0.47, age)) * 0.82); }
		alpha *= (dust ? 0.84 : 0.72) * (1.0 - age * 0.52);
	} else if (family < 1.5) {
		float width = min(1.0 - p.y, (p.y + 1.0) * 2.7);
		float edge = abs(p.x) / max(width, 0.001);
		if (edge > 0.68) { discard; }
		color = mix(hot, vec3(1.45, 0.32, 0.04), smoothstep(0.13, 0.36, edge));
		color = mix(color, ink, smoothstep(0.44, 0.60, edge));
	} else {
		float d = max(max(abs(p.x), abs(p.y)), abs(p.x + p.y) * 0.71);
		if (d > 0.98) { discard; }
		color = mix(vec3(0.27, 0.32, 0.39), ink, step(0.10, p.y));
		color = mix(color, dust ? vec3(0.64, 0.39, 0.20) : hot, step(0.38, p.y));
		color = mix(color, ink, step(0.81, d));
	}
	ALBEDO = color;
	ALPHA = alpha;
}
