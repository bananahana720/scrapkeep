shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float stand = 1.0;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 ball = vec3(0.0, -100000.0, 0.0);
varying vec3 world;
varying float seed;
varying flat vec3 centre;
varying flat vec3 up;
void vertex() {
	seed = INSTANCE_CUSTOM.x;
	if (stand > 0.5) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz),
			INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2] * length(MODEL_MATRIX[2].xyz), MODEL_MATRIX[3]);
	}
	centre = MODELVIEW_MATRIX[3].xyz;
	up = normalize(MODELVIEW_MATRIX[1].xyz);
	world = (INV_VIEW_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float turn = atan(p.y, p.x);
	float lumpy = length(p) + 0.1 * sin(turn * 5.0 + seed) + 0.07 * sin(turn * 9.0 - seed * 3.0);
	float body = 1.0 - smoothstep(0.82, 0.92, lumpy);
	float lit = smoothstep(-0.55, 0.65, -p.y + 0.3 * sin(p.x * 4.0 + seed * 2.0));
	vec3 tone = COLOR.rgb * mix(0.38, 1.0, mix(1.0, lit, stand));
	ALBEDO = tone * mix(1.0, 0.5, smoothstep(0.62, 0.8, lumpy) * stand);
	vec3 eye = INV_VIEW_MATRIX[3].xyz;
	vec3 ray = normalize(world - eye);
	float along = dot(ball - eye, ray);
	float behind = smoothstep(0.0, 1.5, length(world - eye) - along);
	ALPHA = COLOR.a * body * mix(1.0, behind * smoothstep(3.0, 8.0, length(world - eye)), stand);
	if (stand < 0.5) {
		// The patch is burnt into ground. Where none lies close under it, past an edge or against the sky, there is no patch.
		float z = textureLod(scene_depth, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		z = z * 2.0 - 1.0;
#endif
		vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
		float below = dot(hit.xyz / max(0.00001, hit.w) - centre, up);
		ALPHA *= 1.0 - smoothstep(0.8, 1.8, abs(below));
	}
}
