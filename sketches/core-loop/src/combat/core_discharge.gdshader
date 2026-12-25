shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform int beat;
uniform float progress;
uniform float open_left;
uniform vec4 light_color : source_color;
uniform float intensity;
uniform bool calm;
uniform vec3 streams;
varying float strength;
varying float kind;
varying float seed_v;

void vertex() {
	float id = float(INSTANCE_ID);
	float seed = fract(id * 0.618034 + 0.23);
	float speed = fract(id * 0.4112 + 0.14);
	float angle = id * 2.399963;
	float width = 0.034 + 0.055 * speed;
	float t = UV.x;
	float u = UV.x * 2.0 - 1.0;
	float v = UV.y * 2.0 - 1.0;
	strength = 1.0;
	kind = 0.0;
	seed_v = seed;

	if (beat == 3) {
		// Small depth-tested halo around the glowing opened part: 3 glow layers, 3 light steam wisps, 14 short sparks.
		float left_share = clamp(open_left, 0.0, 1.0);
		float open_scale = mix(0.32, 1.05, left_share);
		float pulse_hz = mix(9.0, 2.4, left_share);
		float pulse = calm ? 1.0 : (0.92 + 0.08 * sin(TIME * pulse_hz + seed * 1.7));
		float life_vis = mix(0.65, 1.0, left_share);
		vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
		vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
		vec3 cam_fwd = normalize(INV_VIEW_MATRIX[2].xyz);
		vec4 out_pos = vec4(0.0, 0.0, -2.0, 1.0);

		if (INSTANCE_ID < 3) {
			// Tight soft cream halo around the lit opened part (body edges in front cut it off).
			kind = 1.0;
			float layer = float(INSTANCE_ID);
			float r = (1.42 + layer * 0.52) * open_scale * pulse;
			vec3 world_center = (MODEL_MATRIX * vec4(0.0, 0.22 + 0.05 * layer, 0.0, 1.0)).xyz;
			world_center -= cam_fwd * (0.04 * layer);
			vec3 world_pos = world_center + cam_right * (u * r) + cam_up * (v * r * 0.90);
			vec4 view = VIEW_MATRIX * vec4(world_pos, 1.0);
			strength = (layer == 0.0 ? 0.62 : (layer == 1.0 ? 0.34 : 0.18)) * life_vis * smoothstep(1.2, 4.0, -view.z);
			out_pos = PROJECTION_MATRIX * view;
		} else if (INSTANCE_ID < 6) {
			// Three small slow cream steam wisps drifting upward from the opening.
			kind = 2.0;
			float idx = float(INSTANCE_ID - 3);
			float rise = calm ? (0.28 + idx * 0.20) : fract(TIME * (0.22 + idx * 0.05) + idx * 0.33);
			float sway = calm ? (idx - 1.0) * 0.24 : ((idx - 1.0) * 0.32 + sin(TIME * 0.85 + idx * 2.1) * 0.18);
			float w = (0.82 + rise * 0.54) * open_scale;
			float h = (0.98 + rise * 0.68) * open_scale;
			vec3 base = vec3(sway * open_scale, (0.35 + rise * 2.05) * open_scale, (idx - 1.0) * 0.12);
			vec3 world_center = (MODEL_MATRIX * vec4(base, 1.0)).xyz;
			vec3 world_pos = world_center + cam_right * (u * w) + cam_up * (v * h);
			vec4 view = VIEW_MATRIX * vec4(world_pos, 1.0);
			float fade = smoothstep(0.0, 0.20, rise) * (1.0 - smoothstep(0.58, 1.0, rise));
			strength = (calm ? 0.28 : fade * 0.42) * life_vis * smoothstep(1.2, 4.0, -view.z);
			out_pos = PROJECTION_MATRIX * view;
		} else if (INSTANCE_ID < 20 && !calm) {
			// Fourteen tiny short sparks drifting out of the opening (hidden under reduced motion).
			kind = 3.0;
			float s_idx = float(INSTANCE_ID - 6);
			float s_seed = fract(s_idx * 0.618034 + 0.17);
			float life = fract(TIME * (0.85 + s_seed * 0.75) + s_idx * 0.29);
			float sa = s_idx * 2.399963;
			float spread = (0.32 + 1.32 * life) * open_scale;
			float lift = (0.18 + (0.9 + 1.1 * s_seed) * life - 0.65 * life * life) * open_scale;
			vec3 world_center = (MODEL_MATRIX * vec4(cos(sa) * spread, lift, sin(sa) * spread, 1.0)).xyz;
			float sr = (0.08 + 0.05 * s_seed) * (1.0 - life * 0.5) * mix(0.68, 1.0, left_share);
			vec3 world_pos = world_center + cam_right * (u * sr) + cam_up * (v * sr * 1.4);
			vec4 view = VIEW_MATRIX * vec4(world_pos, 1.0);
			strength = (1.0 - smoothstep(0.5, 1.0, life)) * 0.88 * life_vis * smoothstep(1.2, 4.0, -view.z);
			out_pos = PROJECTION_MATRIX * view;
		} else {
			strength = 0.0;
		}
		POSITION = out_pos;
	} else {
		float radius;
		float height;
		vec3 axis = vec3(cos(angle), 0.0, sin(angle));
		if (beat == 1) {
			// Streams pull inward. Their ends meet the head on the committed tick.
			float pull = mix(pow(progress, 1.6), progress, seed);
			float lead = mix(3.4 + 6.0 * seed, 1.95, pull);
			radius = lead + (1.0 - t) * (0.46 + progress * 1.7) * (0.5 + speed);
			angle = TAU * mod(id, streams.x) / streams.x + (speed - 0.5) * 0.53;
			angle += streams.y * (1.0 - t * progress) + 0.16 * (1.0 - t) * (1.0 - t);
			height = (seed - 0.5) * radius * streams.z + 1.3 * t * (1.0 - t);
			strength = (0.18 + 0.82 * progress) * (0.35 + 0.65 * speed);
			axis = vec3(cos(angle), 0.0, sin(angle));
		} else {
			float flight = progress * (0.64 + seed * 0.36) * (0.68 + t * 0.32);
			float reach = beat == 4 ? 10.0 : 7.5;
			radius = 1.5 + reach * flight * (0.38 + speed * 0.62);
			height = (beat == 2 ? -5.0 : 4.8 * (seed - 0.35)) * flight - 4.0 * flight * flight;
			strength = 1.0 - smoothstep(0.45, 1.0, progress);
			width *= beat == 4 ? 2.0 : 1.35;
		}
		if (calm) {
			radius = 3.2 - t * 0.8;
			height = 0.0;
			strength *= step(0.73, speed);
		}
		vec3 pos = axis * radius + vec3(0.0, height, 0.0);
		vec4 view = MODELVIEW_MATRIX * vec4(pos, 1.0);
		vec2 ray = (MODELVIEW_MATRIX * vec4(axis, 0.0)).xy;
		view.xy += vec2(-ray.y, ray.x) * v * width * (0.2 + t);
		strength *= smoothstep(1.2, 4.0, -view.z);
		POSITION = PROJECTION_MATRIX * view;
	}
}

void fragment() {
	if (beat == 3) {
		vec2 q = UV * 2.0 - 1.0;
		float d = length(q);
		if (kind < 1.5) {
			// Soft cream interior glow: warm cream throughout, only very centre nudges near warm white.
			float fall = exp(-d * d * 4.4) * smoothstep(1.0, 0.25, d);
			float core = smoothstep(0.42, 0.0, d);
			ALBEDO = mix(light_color.rgb, vec3(0.99, 0.94, 0.82), core * 0.42) * mix(1.05, 1.28, core);
			ALPHA = clamp(fall * strength * intensity, 0.0, 0.92);
		} else if (kind < 2.5) {
			// Soft drifting cream steam wisp with gentle organic ripple.
			float wisp = 1.0 + 0.22 * sin(q.y * 5.2 + TIME * 1.4 + seed_v * 6.0) * cos(q.x * 3.8 + seed_v * 4.0);
			float nd = length(vec2(q.x * 1.12, q.y * 0.95)) * wisp;
			float soft = smoothstep(0.98, 0.14, nd) * smoothstep(-1.0, -0.32, q.y);
			ALBEDO = light_color.rgb * 1.06;
			ALPHA = clamp(soft * strength * intensity, 0.0, 0.72);
		} else {
			// Small short warm-cream spark fleck.
			float dot_a = smoothstep(0.85, 0.15, d);
			ALBEDO = mix(light_color.rgb, vec3(1.0, 0.95, 0.84), smoothstep(0.5, 0.0, d) * 0.55) * 1.32;
			ALPHA = clamp(dot_a * strength * intensity, 0.0, 0.95);
		}
	} else {
		// A ribbon thinner than a pixel is asked for points past its own edge. Below zero it would draw black dots.
		float hot = max(1.0 - abs(UV.y * 2.0 - 1.0), 0.0);
		ALBEDO = mix(light_color.rgb, vec3(1.0, 0.95, 0.76), hot * hot * 0.66) * 2.4;
		ALPHA = clamp(strength * intensity * hot * clamp(UV.x, 0.0, 1.0), 0.0, 1.0);
	}
}
