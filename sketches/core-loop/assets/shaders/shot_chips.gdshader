shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float now = 0.0;
uniform float wrap = 8.0;
uniform float fall = 22.0;
uniform float opacity = 1.0;
uniform float soft = 0.0;
varying float left;
varying float lit;
void vertex() {
	float streak = step(1.5, COLOR.a);
	float life = COLOR.a - 2.0 * streak;
	float age = mod(now - INSTANCE_CUSTOM.w + wrap, wrap);
	float t = clamp(age / life, 0.0, 1.0);
	left = 1.0 - t;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float pull = fall * mix(1.0, 0.12, soft);
	vec3 at = MODEL_MATRIX[3].xyz + INSTANCE_CUSTOM.xyz * age - vec3(0.0, 0.5 * pull * age * age, 0.0);
	vec3 flight = INSTANCE_CUSTOM.xyz - vec3(0.0, pull * age, 0.0);
	float turn = age * 14.0 + INSTANCE_CUSTOM.x * 5.0;
	vec3 ahead = normalize(mix(vec3(cos(turn), sin(turn * 0.7), sin(turn)), flight + vec3(0.001), streak));
	vec3 across = normalize(cross(ahead, vec3(0.13, 1.0, 0.07)));
	vec3 over = cross(across, ahead);
	vec3 hard = (across * VERTEX.x * size.x + over * VERTEX.y * size.y + ahead * VERTEX.z * size.z) * mix(1.0, 0.25, t * t);
	vec3 facing = (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size.x * mix(0.5, 1.6, t);
	lit = mix(0.72 + 0.28 * (across.y * NORMAL.x + over.y * NORMAL.y + ahead.y * NORMAL.z), 1.0, soft);
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = at + mix(hard, facing, soft) * step(age, life);
}
void fragment() {
	float body = 1.0 - smoothstep(0.6, 0.95, length(UV * 2.0 - 1.0));
	ALBEDO = COLOR.rgb * lit;
	ALPHA = opacity * mix(1.0, body * 0.6 * left, soft);
}
