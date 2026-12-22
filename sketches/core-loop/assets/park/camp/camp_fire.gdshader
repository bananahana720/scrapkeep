shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

// A wood fire inside a box one unit wide and deep and two high, its foot on the box's floor. The lens looks
// through it in short steps and adds up what burns there, so the flames have depth from every side.
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform float strength = 1.0;
uniform float pace = 1.0;

const int STEPS = 22;

varying vec3 inside;

float speck(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1130, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float cloud(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 e = vec2(0.0, 1.0);
	return mix(mix(mix(speck(cell), speck(cell + e.yxx), f.x), mix(speck(cell + e.xyx), speck(cell + e.yyx), f.x), f.y),
			mix(mix(speck(cell + e.xxy), speck(cell + e.yxy), f.x), mix(speck(cell + e.xyy), speck(cell + e.yyy), f.x), f.y), f.z);
}

void vertex() {
	inside = VERTEX;
}

// How hot the air is at p, nothing outside the flames.
float heat(vec3 p, float t) {
	// The bed is a boiler cut in half: below its rim nothing burns outside the shell.
	vec2 shell = vec2(p.x * 2.1, p.y * 1.05 + 0.32);
	if (shell.y < 0.0 && dot(shell, shell) > 0.94) {
		return -1.0;
	}
	float up = p.y + 1.0;
	vec3 q = p;
	q.x += (cloud(vec3(p.x * 2.1, up * 1.7 - t * 1.9, 4.0 + p.z * 2.1)) - 0.5) * 0.50 * up;
	q.z += (cloud(vec3(p.z * 2.1, up * 1.7 - t * 1.7, 9.0 + p.x * 2.1)) - 0.5) * 0.44 * up;
	float n = 0.62 * cloud(vec3(q.x * 5.4, up * 2.3 - t * 3.0, q.z * 5.4)) + 0.38 * cloud(vec3(q.x * 11.0, up * 4.6 - t * 4.7, q.z * 11.0));
	// Tongues: some spots of the bed burn high, others hardly.
	float bed = 0.55 + 0.75 * cloud(vec3(q.x * 4.0, t * 0.7, q.z * 4.0));
	float away = length(q.xz * vec2(2.5, 2.1));
	return (1.0 - away) * 0.95 + (n - 0.62) * 1.55 - up * 0.62 / bed + 0.10;
}

void fragment() {
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 way = inside - eye;
	float far = length(way);
	way /= far;
	vec3 low = (vec3(-0.5, -1.0, -0.5) - eye) / way;
	vec3 high = (vec3(0.5, 1.0, 0.5) - eye) / way;
	vec3 enter = min(low, high);
	float near = max(max(enter.x, max(enter.y, enter.z)), 0.0);
	// Stop where something solid stands in the fire.
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).r, 1.0);
	vec3 wall = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(seen.xyz / seen.w, 1.0)).xyz;
	far = min(far, dot(wall - eye, way));
	if (far <= near) {
		discard;
	}
	float t = TIME * pace;
	float step_m = (far - near) / float(STEPS);
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 light = vec3(0.0);
	for (int i = 0; i < STEPS; i++) {
		vec3 p = eye + way * (near + step_m * (float(i) + jitter));
		float h = heat(p, t);
		if (h > 0.0) {
			float hot = smoothstep(0.0, 0.62, h);
			vec3 glow = mix(vec3(1.0, 0.10, 0.008), vec3(1.0, 0.36, 0.045), hot);
			glow = mix(glow, vec3(1.0, 0.62, 0.17), smoothstep(0.6, 1.0, hot));
			light += glow * smoothstep(0.0, 0.16, h) * (0.5 + 1.9 * hot) * step_m;
		}
	}
	// Deep fire glows no brighter than its hottest tongue, so the body keeps its orange.
	light *= 5.0;
	ALBEDO = light / (1.0 + 0.42 * max(light.r, max(light.g, light.b))) * strength;
}
