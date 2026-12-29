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
uniform float scatter_g = 0.62;
uniform float motion_scale = 1.0;
varying vec3 eye;
varying vec3 back;
// Between which shares of the shaft's length below the hole the light comes up.
varying vec2 dawn;
// What is left of the light for a lens beside or in the shaft.
varying flat float apart;

const int STEPS = 8;
// Dust this near the lens is not seen, and comes in over these metres.
const vec2 NEAR_M = vec2(6.0, 34.0);
// From inside, a shaft is a sheet over the whole picture. It thins from this many of its radii off the middle to that.
const vec2 BESIDE = vec2(2.6, 1.0);
const float INSIDE = 0.22;

float hg_phase(float cos_theta, float g) {
	float g2 = g * g;
	float denom = max(1.0 + g2 - 2.0 * g * cos_theta, 0.06);
	float raw = (1.0 - g2) / (denom * sqrt(denom));
	float side = (1.0 - g2) / pow(1.0 + g2, 1.5);
	float norm = raw / max(side, 0.001);
	return clamp(norm / (1.0 + 0.35 * max(norm - 1.0, 0.0)), 0.35, 1.95);
}

// Slow banks of dust, 0 to 1. Waves instead of env_noise2: its cells can disagree by a rounding error about the corner they
// share, and in light as wide as the sky that shows as a straight edge.
float banks(vec2 p) {
	vec2 q = p + .6 * sin(p.yx * 1.7 + vec2(.4, 2.1));
	return .5 + .27 * sin(q.x * 2.3 + q.y * .8) + .23 * sin(q.y * 2.9 - q.x * 1.1 + 1.3);
}

void vertex() {
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	back = VERTEX;
	// The light always begins in the hole: begun lower, its top hangs in the air as a round dome. Seen from far off
	// the roof cuts across it, so there it comes up more slowly and is still faint along the roof's edge.
	float tall = length(MODEL_MATRIX[1].xyz);
	float steep = -eye.y * tall / max(length(eye.xz), 1.0);
	float middle_off = length(eye.xz) / (radius_m * (1.0 - spread * clamp(eye.y, -1.0, 0.0)));
	// Over the hole or under the floor the lens is not in it.
	float level = smoothstep(-1.25, -1.0, eye.y) * (1.0 - smoothstep(0.0, 0.25, eye.y));
	apart = mix(1.0, INSIDE, level * (1.0 - smoothstep(BESIDE.y, BESIDE.x, middle_off)));
	dawn = vec2(0.0, max(min(12.0 / tall, .55), mix(.35, 0.0, smoothstep(.3, 1.1, steep))));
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
	float ign = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 view_dir = normalize(world_pos - CAMERA_POSITION_WORLD);
	vec3 beam_dir = -normalize(MODEL_MATRIX[1].xyz);
	float phase = hg_phase(dot(beam_dir, -view_dir), scatter_g);
	float dust = 0.0;
	for (int i = 0; i < STEPS; i++) {
		float metres = start + stretch * (float(i) + ign) / float(STEPS);
		vec3 p = eye + ray * metres;
		float off = length(p.xz) / (radius_m * (1.0 - spread * p.y));
		float core = max(0.0, 1.0 - off * off);
		dust += core * core * smoothstep(dawn.x, dawn.y, -p.y) * (1.0 - smoothstep(.50, .97, -p.y)) * smoothstep(NEAR_M.x, NEAR_M.y, metres);
	}
	// 1 for a level look through the middle; a look along the shaft levels off instead of burning out.
	float depth = dust / float(STEPS) * stretch / (radius_m * 1.0667);
	vec3 middle = eye + ray * (start + stretch * .5);
	float haze = .84 + .32 * banks(vec2(middle.x + middle.z, middle.y * 46.0) * .11 + TIME * motion_scale * vec2(.021, .013));
	ALBEDO = beam_color.rgb;
	ALPHA = alpha_scale * 1.9 * (1.0 - exp(-depth * 1.4)) * haze * apart * phase;
}
