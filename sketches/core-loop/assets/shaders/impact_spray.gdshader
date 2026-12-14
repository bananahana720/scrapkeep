shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform float age = 0.0;
instance uniform float power = 1.0;
instance uniform float size = 1.0;
instance uniform float opacity = 1.0;
instance uniform float heat = 1.0;
instance uniform vec4 paint : source_color = vec4(1.0);
varying flat float family;
varying flat float seed;
varying flat float progress;
varying flat float light;
varying flat float fade;

#include "res://assets/shaders/horde_effects.gdshaderinc"
varying vec3 particle_view;

void vertex() {
	family = float(INSTANCE_ID % 4);
	seed = INSTANCE_CUSTOM.w;
	float chip = 1.0 - step(0.5, family);
	float flare = 1.0 - step(0.5, abs(family - 1.0));
	float duration = mix(mix(0.34, 0.68, seed), mix(0.13, 0.24, seed), flare);
	duration = mix(duration, mix(0.51, 0.78, seed), chip);
	progress = clamp(age / duration, 0.0, 1.0);
	float t = min(age, duration);
	vec3 velocity = mat3(MODEL_MATRIX) * INSTANCE_CUSTOM.xyz * power;
	vec3 gravity = vec3(0.0, -32.0, 0.0);
	vec3 pos = MODEL_MATRIX[3].xyz + (velocity + gravity * (t * 0.5)) * t;
	vec3 eye = CAMERA_POSITION_WORLD - pos;
	float d = length(eye);
	eye /= max(d, 0.001);
	float end = 1.0 - smoothstep(0.64, 1.0, progress);
	fade = opacity * smoothstep(1.3, 3.6, d) * end;
	vec2 q = VERTEX.xy;
	if (chip > 0.5) {
		float a = seed * 26.0 + t * (13.0 + seed * 9.0);
		float b = seed * 8.0 - t * (7.0 + seed * 6.0);
		vec3 right = vec3(cos(a), 0.0, sin(a));
		vec3 up = vec3(-sin(a) * sin(b), cos(b), cos(a) * sin(b));
		vec3 n = cross(right, up);
		light = abs(dot(n, normalize(eye + vec3(0.5, 0.85, -0.25))));
		vec2 plate = vec2(0.36 + 0.26 * seed, 0.22 + 0.18 * fract(seed * 7.9));
		pos += (right * q.x * plate.x + up * q.y * plate.y) * size * end;
	} else {
		vec3 along = normalize(velocity + gravity * t);
		vec3 side = cross(along, eye);
		side /= max(0.001, length(side));
		float width = mix(0.12 + seed * 0.10, 0.22 + seed * 0.21, flare);
		float span = mix(0.56 + seed * 1.02, 1.4 + seed * 1.65, flare);
		span *= 1.0 - 0.72 * progress;
		pos += (side * q.x * width + along * (q.y - 0.30) * span) * size * end;
		light = 1.0;
	}
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	particle_view = (VIEW_MATRIX * vec4(pos, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(particle_view, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 hot = mix(vec3(1.0, 0.44, 0.06), vec3(3.8, 2.55, 1.17), heat);
	vec3 col;
	float alpha = fade;
	if (family < 0.5) {
		float edge = max(max(abs(p.x), abs(p.y)), max(0.65 * p.x - 0.64 * p.y, dot(p, vec2(-0.79, 0.68))));
		if (edge > 0.98) { discard; }
		vec3 enamel = mix(vec3(0.054, 0.064, 0.083), paint.rgb, 0.22 + 0.48 * seed);
		col = enamel * (0.33 + light * 1.4) + vec3(0.8, 0.9, 1.0) * pow(light, 14.0);
		col = mix(col, vec3(0.014, 0.012, 0.017), step(0.78, edge));
		float cut = step(0.63 + 0.17 * p.x, p.y);
		col = mix(col, mix(hot, vec3(1.8, 0.52, 0.045), progress), cut);
		float rivet = distance(p, vec2(-0.47, -0.41));
		col = mix(col, vec3(0.013, 0.015, 0.025), 1.0 - step(0.25, rivet));
		col = mix(col, vec3(0.6, 0.7, 0.78), 1.0 - step(0.13, rivet));
	} else {
		float w = max(0.0, min(1.0 - p.y, 3.2 * (p.y + 1.0)));
		float r = abs(p.x) / max(0.01, w);
		float inner = 1.0 - smoothstep(0.08, 0.40, r);
		float tail = smoothstep(-0.98, 0.85, p.y);
		vec3 rim = family > 2.5 ? vec3(0.035, 0.88, 1.4) : vec3(1.6, 0.33, 0.025);
		col = mix(rim, hot, inner * (1.0 - tail * 0.72));
		col = mix(col, vec3(0.022, 0.018, 0.026), smoothstep(0.49, 0.72, r));
		alpha *= (1.0 - smoothstep(0.65, 0.99, r)) * (1.0 - tail * 0.45);
	}
	ALBEDO = col;
	ALPHA = alpha * horde_coverage(particle_view, horde_ball_view);
}
