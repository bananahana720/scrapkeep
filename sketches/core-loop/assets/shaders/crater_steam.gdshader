shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, unshaded;

// One soft puff: ragged noise that fades at its edge, against whatever it meets, and round the ball.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 pale : source_color = vec3(0.86, 0.80, 0.74);
uniform vec3 lit_below : source_color = vec3(1.0, 0.55, 0.24);
uniform float mouth_y = -50.0;
uniform float thick = 0.34;
// Where the ball is drawn, set each frame.
uniform vec3 ball = vec3(0.0, -10000.0, 0.0);

varying flat float seed;
varying vec3 at;
varying float age;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(i), hash(floor(i + vec2(1.5, 0.5))), f.x), mix(hash(floor(i + vec2(0.5, 1.5))), hash(floor(i + 1.5)), f.x), f.y);
}

void vertex() {
	seed = hash(vec2(float(INSTANCE_ID), 3.1));
	age = INSTANCE_CUSTOM.y;
	float turn = INSTANCE_CUSTOM.x;
	vec3 centre = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	vec2 corner = spin * VERTEX.xy * size;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	at = centre + right * corner.x + up * corner.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float drift = TIME * 0.06;
	float ragged = 0.55 * noise(UV * 3.0 + seed * 40.0 + drift) + 0.3 * noise(UV * 7.0 - seed * 13.0 - drift * 2.0)
			+ 0.15 * noise(UV * 15.0 + seed * 71.0);
	float body = smoothstep(1.0, 0.25, r + 0.75 * (ragged - 0.5)) * smoothstep(0.25, 0.75, ragged);
	float life = smoothstep(0.0, 0.18, age) * (1.0 - smoothstep(0.45, 1.0, age));

	float scene = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 back = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	float soft = smoothstep(0.0, 2.5, VERTEX.z - back.z / back.w);

	// Nothing between the eye and the ball, or just round it.
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 to_ball = ball - eye;
	float reach = length(to_ball);
	vec3 way = to_ball / max(reach, 0.001);
	float along = dot(at - eye, way);
	float aside = length(at - eye - way * along);
	float window = max(smoothstep(2.0, 5.5, aside), smoothstep(reach + 1.0, reach + 6.0, along));

	float warm = exp(-max(at.y - mouth_y, 0.0) / 7.0);
	ALBEDO = mix(pale * (0.62 + 0.45 * ragged), lit_below, warm * 0.7);
	ALPHA = body * life * soft * window * thick * smoothstep(1.0, 6.0, -VERTEX.z);
}
