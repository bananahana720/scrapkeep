shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform float age = 0.0;
instance uniform float heat = 1.0;
varying flat float fade;
varying flat float streak;
varying vec2 local;

void vertex() {
	float span = INSTANCE_CUSTOM.z;
	float size = INSTANCE_CUSTOM.w;
	float progress = clamp(age / span, 0.0, 1.0);
	vec3 travel = vec3(INSTANCE_CUSTOM.x, 0.0, INSTANCE_CUSTOM.y);
	vec3 rise = vec3(0.0, 10.8 * span * span, 0.0);
	vec3 point = MODEL_MATRIX[3].xyz + travel * progress * (2.0 - progress) + rise * progress * (1.0 - progress);
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(point, 1.0);
	vec2 pixel = vec2(PROJECTION_MATRIX[0][0] / PROJECTION_MATRIX[1][1], 1.0) / 360.0;
	fade = (1.0 - smoothstep(0.83, 1.0, progress)) * smoothstep(0.3, 1.5, clip.w);
	vec2 offset;
	if (INSTANCE_ID % 7 == 0) {
		float spin = (5.0 + 9.0 * fract(size * 13.0)) * age;
		vec2 axis = vec2(cos(spin), sin(spin));
		local = VERTEX.xy * 2.0;
		offset = axis * local.x * 10.0 + vec2(-axis.y, axis.x) * local.y * (3.8 + 2.0 * sin(1.61 * spin));
		streak = -1.0;
	} else {
		vec3 motion = (travel * (2.0 - 2.0 * progress) + rise * (1.0 - 2.0 * progress)) / span;
		vec4 tail = PROJECTION_MATRIX * VIEW_MATRIX * vec4(point - motion * 0.026, 1.0);
		vec2 delta = (clip.xy / max(0.01, clip.w) - tail.xy / max(0.01, tail.w)) / pixel;
		float distance_px = length(delta);
		vec2 axis = distance_px > 0.001 ? delta / distance_px : vec2(0.0, 1.0);
		streak = min(44.0, distance_px) / size;
		local = vec2(VERTEX.x * 24.0, VERTEX.y * (24.0 + streak) - 0.5 * streak);
		offset = axis * local.y + vec2(-axis.y, axis.x) * local.x;
	}
	clip.xy += offset * pixel * size * clip.w * step(0.001, fade);
	POSITION = clip;
}

void fragment() {
	if (streak < 0.0) {
		float edge = abs(local.x) + abs(local.y);
		float facet = step(0.02, local.y) * (1.0 - smoothstep(0.81, 0.94, edge));
		ALBEDO = mix(vec3(0.008, 0.014, 0.024), vec3(2.2, 0.96, 0.09), facet * heat);
		ALPHA = fade * (1.0 - smoothstep(0.9, 1.0, edge));
	} else {
		float radius = length(vec2(local.x, local.y - clamp(local.y, -streak, 0.0)));
		float glow = 1.0 - smoothstep(0.0, 12.0, length(local));
		float inner = (1.0 - smoothstep(0.5, 1.2, radius)) * smoothstep(-streak - 0.5, 0.0, local.y);
		ALBEDO = mix(vec3(2.9, 0.33, 0.012), vec3(5.0, 3.2, 1.35), inner * heat);
		ALPHA = fade * heat * max(0.68 * glow * glow, 1.0 - smoothstep(1.4, 2.3, radius));
	}
}
