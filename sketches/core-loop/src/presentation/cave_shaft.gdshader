shader_type spatial;
render_mode unshaded, cull_front, blend_add, depth_draw_never, depth_test_disabled, fog_disabled;

// Daylight in the dusty air under a hole of the cave's roof. The mesh is only the box the light lies in:
// what is drawn is how much lit dust the line of sight crosses, so the shaft has no side to see.
// In its own space the shaft runs from y = 0 at the hole down to y = -1 just under the ground, x and z in metres.
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 beam_color : source_color;
uniform float alpha_scale = 0.08;
uniform float radius_m = 12.0;
// How much wider the shaft is at the ground than at the hole.
uniform float spread = 0.25;
varying vec3 eye;
varying vec3 back;
// Between which shares of the shaft's length below the hole the light comes up.
varying vec2 dawn;

const int STEPS = 8;

// Slow banks of dust, 0 to 1. Waves instead of env_noise2: its cells can disagree by a rounding error about the corner they
// share, and in light as wide as the sky that shows as a straight edge.
float banks(vec2 p) {
	vec2 q = p + .6 * sin(p.yx * 1.7 + vec2(.4, 2.1));
	return .5 + .27 * sin(q.x * 2.3 + q.y * .8) + .23 * sin(q.y * 2.9 - q.x * 1.1 + 1.3);
}

void vertex() {
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	back = VERTEX;
	// Seen from below the light begins in the hole. Seen from far off the roof hides the hole, and light that
	// was already at full strength there would be cut along the roof's edge: it begins lower and comes up slowly.
	float tall = length(MODEL_MATRIX[1].xyz);
	float steep = -eye.y * tall / max(length(eye.xz), 1.0);
	dawn = mix(vec2(.20, .62), vec2(0.0, min(12.0 / tall, .55)), smoothstep(.3, 1.1, steep));
}

void fragment() {
	vec3 ray = (back - eye) / length(VERTEX);
	float z = texture(scene_depth, SCREEN_UV).r;
	vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float seen = length(surface.xyz) / max(surface.w, .00001);
	// The stretch of the line of sight inside the widest part of the shaft, down to the first solid thing.
	float wide = radius_m * (1.0 + spread);
	float a = max(dot(ray.xz, ray.xz), .000001);
	float b = dot(eye.xz, ray.xz);
	float root = b * b - a * (dot(eye.xz, eye.xz) - wide * wide);
	if (root <= 0.0) {
		discard;
	}
	root = sqrt(root);
	float slope = abs(ray.y) < .000001 ? .000001 : ray.y;
	float hole = -eye.y / slope;
	float foot = (-1.0 - eye.y) / slope;
	float start = max(max((-b - root) / a, min(hole, foot)), 0.0);
	float stop = min(min((-b + root) / a, max(hole, foot)), seen);
	float stretch = stop - start;
	if (stretch <= 0.0) {
		discard;
	}
	float dust = 0.0;
	for (int i = 0; i < STEPS; i++) {
		vec3 p = eye + ray * (start + stretch * (float(i) + .5) / float(STEPS));
		float off = length(p.xz) / (radius_m * (1.0 - spread * p.y));
		float core = max(0.0, 1.0 - off * off);
		dust += core * core * smoothstep(dawn.x, dawn.y, -p.y) * (1.0 - smoothstep(.50, .97, -p.y));
	}
	// 1 for a level look through the middle; a look along the shaft levels off instead of burning out.
	float depth = dust / float(STEPS) * stretch / (radius_m * 1.0667);
	vec3 middle = eye + ray * (start + stretch * .5);
	float haze = .84 + .32 * banks(vec2(middle.x + middle.z, middle.y * 46.0) * .11 + TIME * vec2(.021, .013));
	ALBEDO = beam_color.rgb;
	ALPHA = alpha_scale * 1.9 * (1.0 - exp(-depth * 1.4)) * haze;
}
