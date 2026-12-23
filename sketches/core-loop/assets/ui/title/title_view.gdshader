shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_always;

// Camp as tools/title_view_bake.gd rendered it, put back where it stood: the light before the lens graded
// it, and how far off every point is. So whatever is really there stands behind the nearer things and
// before the farther ones, throws its shadow, and the picture shifts when the lens moves a little.
uniform sampler2D base : source_color, filter_linear, repeat_disable;
uniform sampler2D lamp : source_color, filter_linear, repeat_disable;
uniform sampler2D fire : source_color, filter_linear, repeat_disable;
uniform sampler2D reach : filter_nearest, repeat_disable;
// How near things are, without edges, 3 m being 1. The picture shifts by this, so nothing thin tears.
uniform sampler2D near : filter_linear, repeat_disable;
uniform mat4 lens;
uniform mat4 to_lens;
uniform vec2 half_view = vec2(0.87, 0.364);
uniform vec3 lamp_at;
uniform vec3 fire_at;
uniform float fire_level = 1.0;
// The balls that stand in it: middle and radius.
uniform vec4 balls[4];

vec3 light_of(sampler2D sheet, vec2 at) {
	vec3 e = min(texture(sheet, at).rgb, vec3(0.995));
	return e / (1.0 - e);
}

float metres(vec2 at) {
	vec2 pack = texture(reach, at).rg;
	return exp2((pack.r * 255.0 + pack.g) / 255.0 * 13.0) - 1.0;
}

// How much of the light at `from` gets past the ball to p.
float past(vec3 p, vec3 from, vec4 ball) {
	vec3 way = from - p;
	float along = clamp(dot(ball.xyz - p, way) / dot(way, way), 0.0, 1.0);
	float gap = distance(p + way * along, ball.xyz);
	float soft = 0.05 + 0.14 * along;
	return along <= 0.0 ? 1.0 : smoothstep(ball.w * (1.0 - soft), ball.w * (1.0 + soft), gap);
}

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 way = normalize((INV_VIEW_MATRIX * vec4(seen.xyz / seen.w, 0.0)).xyz);
	vec3 eye = CAMERA_POSITION_WORLD;
	float far = 4000.0;
	vec2 at = vec2(0.5);
	for (int i = 0; i < 4; i++) {
		vec3 q = (to_lens * vec4(eye + way * far, 1.0)).xyz;
		at = clamp(q.xy / max(-q.z, 0.01) / half_view * vec2(0.5, -0.5) + 0.5, vec2(0.0005), vec2(0.9995));
		far = 3.0 / max(texture(near, at).r, 0.0008);
	}
	vec3 ray = normalize(vec3((at - 0.5) * vec2(2.0, -2.0) * half_view, -1.0));
	vec3 p = eye + way * max(0.3, dot((lens * vec4(ray * metres(at), 1.0)).xyz - eye, way));
	float open = 1.0;
	float under_lamp = 1.0;
	float by_fire = 1.0;
	for (int i = 0; i < 4; i++) {
		if (balls[i].w > 0.0) {
			vec3 to = balls[i].xyz - p;
			float gap = max(length(to), balls[i].w);
			float cover = balls[i].w / gap;
			open *= 1.0 - 0.92 * cover * cover * clamp(to.y / gap * 0.8 + 0.2, 0.0, 1.0);
			under_lamp *= past(p, lamp_at, balls[i]);
			by_fire *= past(p, fire_at, balls[i]);
		}
	}
	ALBEDO = light_of(base, at) * open + light_of(lamp, at) * under_lamp + light_of(fire, at) * by_fire * fire_level;
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	// Never as far as nothing at all, or the sky behind would cover it.
	DEPTH = clamp(clip.z / clip.w, 0.00001, 1.0);
}
