shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform int beat;
uniform float progress;
uniform float open_left;
uniform vec4 light_color : source_color;
uniform float intensity;
uniform bool calm;
uniform vec3 streams;
varying float strength;

void vertex() {
	float id = float(INSTANCE_ID);
	float seed = fract(id * 0.618034 + 0.23);
	float speed = fract(id * 0.4112 + 0.14);
	float angle = id * 2.399963;
	float width = 0.034 + 0.055 * speed;
	float t = UV.x;
	float radius;
	float height;
	vec3 axis = vec3(cos(angle), 0.0, sin(angle));
	vec3 pos;
	vec3 dir = axis;
	strength = 1.0;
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
		dir = axis;
		pos = axis * radius + vec3(0.0, height, 0.0);
	} else if (beat == 3) {
		// Three readable shape layers that shrink cleanly as a timed opening closes.
		float left_share = clamp(open_left, 0.0, 1.0);
		float open_scale = mix(0.26, 1.0, left_share);
		float flare = calm ? 0.0 : sin(clamp(progress, 0.0, 1.0) * 3.14159) * 0.14;
		float pulse = calm ? 1.0 : (0.94 + 0.06 * sin(TIME * 6.5 + seed * TAU));
		if (speed >= 0.64) {
			// Inner radial crown rays flaring out from the open gap.
			float ray_len = (2.6 + 1.15 * seed) * open_scale + flare * 2.0;
			radius = 0.25 + ray_len * t;
			height = (seed - 0.5) * (0.65 + 1.95 * open_scale) * t;
			float ray_a = TAU * fract((id + 0.5) / 26.0);
			axis = vec3(cos(ray_a), 0.0, sin(ray_a));
			dir = axis;
			width = (0.26 + 0.10 * seed) * (1.0 - smoothstep(0.35, 1.0, t)) * mix(0.72, 1.0, left_share);
			strength = (0.78 + 0.22 * (1.0 - t)) * pulse;
			pos = axis * radius + vec3(0.0, height, 0.0);
		} else if (speed >= 0.38) {
			// Closing aperture collar arcs framing the exact open spot (reads in greyscale and reduced motion).
			float ring_r = 0.95 + (2.35 * open_scale + flare * 1.4);
			float seg_base = TAU * fract((id * 0.19) + 0.07);
			float arc_span = 0.42 + 0.18 * seed;
			float a = seg_base + (t - 0.5) * arc_span;
			axis = vec3(cos(a), 0.0, sin(a));
			dir = vec3(-sin(a), 0.0, cos(a));
			height = (seed - 0.5) * 1.65 * open_scale;
			width = (0.22 + 0.06 * seed) * mix(0.75, 1.0, left_share);
			strength = 0.88 * pulse * (1.0 - abs(t - 0.5) * 1.25);
			pos = axis * ring_r + vec3(0.0, height, 0.0);
		} else {
			// Venting cream steam and spark plumes rising out of the gap.
			if (calm) {
				radius = 0.0;
				height = 0.0;
				width = 0.0;
				strength = 0.0;
				pos = vec3(0.0);
			} else {
				float rise = fract(TIME * (0.75 + speed * 1.1) + seed);
				float swirl = angle + rise * 1.4 + t * 0.55;
				axis = vec3(cos(swirl), 0.0, sin(swirl));
				dir = normalize(axis * 0.65 + vec3(0.0, 0.76, 0.0));
				radius = (0.4 + 2.4 * rise * open_scale) + t * 0.75 * open_scale;
				height = (0.35 + (2.4 + 2.4 * speed) * rise * open_scale) + t * 0.95 * open_scale;
				width = (0.14 + 0.14 * speed) * (1.0 - rise * 0.55) * mix(0.6, 1.0, left_share);
				strength = (1.0 - smoothstep(0.45, 1.0, rise)) * 0.72 * mix(0.45, 1.0, left_share);
				pos = axis * radius + vec3(0.0, height, 0.0);
			}
		}
	} else {
		float flight = progress * (0.64 + seed * 0.36) * (0.68 + t * 0.32);
		float reach = beat == 4 ? 10.0 : 7.5;
		radius = 1.5 + reach * flight * (0.38 + speed * 0.62);
		height = (beat == 2 ? -5.0 : 4.8 * (seed - 0.35)) * flight - 4.0 * flight * flight;
		strength = 1.0 - smoothstep(0.45, 1.0, progress);
		width *= beat == 4 ? 2.0 : 1.35;
		pos = axis * radius + vec3(0.0, height, 0.0);
	}
	if (calm && beat != 3) {
		radius = 3.2 - t * 0.8;
		height = 0.0;
		strength *= step(0.73, speed);
		pos = axis * radius + vec3(0.0, height, 0.0);
	}
	vec4 view = MODELVIEW_MATRIX * vec4(pos, 1.0);
	vec2 ray = (MODELVIEW_MATRIX * vec4(dir, 0.0)).xy;
	if (beat == 3) {
		float rlen = max(length(ray), 0.001);
		ray /= rlen;
		view.xy += vec2(-ray.y, ray.x) * (UV.y * 2.0 - 1.0) * width;
	} else {
		view.xy += vec2(-ray.y, ray.x) * (UV.y * 2.0 - 1.0) * width * (0.2 + t);
	}
	strength *= smoothstep(1.2, 4.0, -view.z);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	// A ribbon thinner than a pixel is asked for points past its own edge. Below zero it would draw black dots.
	float hot = max(1.0 - abs(UV.y * 2.0 - 1.0), 0.0);
	if (beat == 3) {
		// Soft warm ivory-cream core staying clear of orange and amber work lamps.
		float tip = smoothstep(0.0, 0.18, UV.x) * (1.0 - smoothstep(0.82, 1.0, UV.x));
		ALBEDO = mix(light_color.rgb, vec3(1.0, 0.98, 0.92), hot * hot * 0.55) * 1.9;
		ALPHA = strength * intensity * hot * tip;
	} else {
		ALBEDO = mix(light_color.rgb, vec3(1.0, 0.95, 0.76), hot * hot * 0.66) * 2.4;
		ALPHA = strength * intensity * hot * clamp(UV.x, 0.0, 1.0);
	}
}
