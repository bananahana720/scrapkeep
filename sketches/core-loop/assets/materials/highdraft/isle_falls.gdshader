shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

// Water that falls three hundred metres through open air (isle_falls.gd says what each point of the mesh carries). A flat
// ribbon that always shows the eye its broad side. It takes its light from the air, so it is never brighter than the clouds.
uniform vec3 haze : source_color = vec3(0.94, 0.75, 0.56);
// Seconds from the pipe to the end. The share of the fall runs evenly in time, so clumps stretch as they get faster.
uniform float fall_s = 7.8;
uniform float clumps = 15.0;
// 1.0, or less under reduced motion.
global uniform float water_flow_scale;

varying float left;
varying float stream;
varying float wide_m;
varying float near;

float grain(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float eddy(vec2 p) {
	vec2 a = floor(p);
	vec2 b = floor(a + 1.5);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(a), grain(vec2(b.x, a.y)), f.x), mix(grain(vec2(a.x, b.y)), grain(b), f.x), f.y);
}

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 across = normalize(cross(way, at - CAMERA_POSITION_WORLD) + vec3(0.0001, 0.0, 0.0));
	at += across * UV.x * UV2.x;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at, 1.0)).xyz;
	left = UV2.y;
	wide_m = UV2.x;
	stream = COLOR.r;
	near = distance(at, CAMERA_POSITION_WORLD);
}

void fragment() {
	float run = UV.y * clumps - TIME * water_flow_scale * clumps / fall_s;
	vec2 p = vec2(UV.x * wide_m * 0.28 + stream * 57.0, run + stream * 31.0);
	float big = eddy(p * vec2(0.55, 0.8));
	float small = eddy(p * vec2(1.9, 2.6) + big * 1.3);
	float torn = big * 0.6 + small * 0.4;
	// The edge frays too: where a clump is thick it reaches further out.
	float edge = 1.0 - smoothstep(0.25 + 0.45 * left * torn, 0.55 + 0.45 * torn, abs(UV.x));
	// At the pipe all of it is water. Further down only the thick clumps are, with thin spray between them.
	float water = smoothstep(0.62 - 0.9 * left, 1.05 - 0.75 * left, torn);
	float spray = 0.27 * left * (1.0 - UV.x * UV.x);
	ALBEDO = dot(haze, vec3(0.2126, 0.7152, 0.0722)) * vec3(0.93, 1.0, 1.05) * mix(0.78, 1.0, small);
	ALPHA = clamp(max(water * edge * sqrt(left), spray), 0.0, 1.0) * 0.92 * smoothstep(3.0, 18.0, near);
}
