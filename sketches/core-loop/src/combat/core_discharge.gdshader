shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform int beat;
uniform float progress;
uniform vec4 light_color : source_color;
uniform float intensity;
uniform bool calm;
uniform vec3 streams;
uniform float stored;
varying float strength;

void vertex() {
	// Few brackets stand round an open core, and more with every hit the player puts into it.
	float standing = mix(0.79, 0.3, stored);
	float id = float(INSTANCE_ID);
	float seed = fract(id * 0.618034 + 0.23);
	float speed = fract(id * 0.4112 + 0.14);
	float angle = id * 2.399963;
	float width = 0.034 + 0.055 * speed;
	float t = UV.x;
	float radius;
	float height;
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
	} else if (beat == 3 && (speed > standing || calm)) {
		// Keep the brackets even as the outer sparks subside.
		radius = 3.25 - 1.15 * t + (calm ? 0.0 : 1.4 * (1.0 - progress));
		height = (seed - 0.5) * 3.2 * (1.0 - t);
		strength = step(standing, speed);
		width = 0.15 * (1.0 - smoothstep(0.48, 1.0, t));
	} else {
		float flight = progress * (0.64 + seed * 0.36) * (0.68 + t * 0.32);
		float reach = beat == 4 ? 10.0 : 7.5;
		radius = 1.5 + reach * flight * (0.38 + speed * 0.62);
		height = (beat == 2 ? -5.0 : 4.8 * (seed - 0.35)) * flight - 4.0 * flight * flight;
		strength = 1.0 - smoothstep(0.45, 1.0, progress);
		width *= beat == 4 ? 2.0 : 1.35;
	}
	if (calm && beat != 3) {
		radius = 3.2 - t * 0.8;
		height = 0.0;
		strength *= step(0.73, speed);
	}
	vec3 axis = vec3(cos(angle), 0.0, sin(angle));
	vec3 pos = axis * radius + vec3(0.0, height, 0.0);
	vec4 view = MODELVIEW_MATRIX * vec4(pos, 1.0);
	vec2 ray = (MODELVIEW_MATRIX * vec4(axis, 0.0)).xy;
	view.xy += vec2(-ray.y, ray.x) * (UV.y * 2.0 - 1.0) * width * (0.2 + t);
	strength *= smoothstep(1.2, 4.0, -view.z);
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	// A ribbon thinner than a pixel is asked for points past its own edge. Below zero it would draw black dots.
	float hot = max(1.0 - abs(UV.y * 2.0 - 1.0), 0.0);
	ALBEDO = mix(light_color.rgb, vec3(1.0, 0.95, 0.76), hot * hot * 0.66) * 2.4;
	ALPHA = strength * intensity * hot * clamp(UV.x, 0.0, 1.0);
}
