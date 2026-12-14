shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D grain : repeat_enable;
uniform float drift;
uniform float pressure;
varying float brightness;

void vertex() {
	float seed = UV2.x;
	brightness = 1.0;
	if (UV2.y > 0.5) {
		float speed = fract(seed * 31.7);
		float phase = fract(seed + drift * (0.015 + 0.045 * speed));
		VERTEX.y = mix(0.5, 32.0, phase);
		VERTEX.x += sin(phase * 8.0 + seed * 19.2) * 1.6;
		vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		eye.xy += (UV * 2.0 - 1.0) * vec2(0.035, 0.04 + speed * 0.15);
		POSITION = PROJECTION_MATRIX * eye;
		brightness = smoothstep(3.0, 9.0, -eye.z) * sin(phase * PI) * (0.14 + 0.75 * speed);
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	float seed = UV2.x;
	vec3 plume = mix(vec3(0.19, 0.41, 0.50), vec3(0.91, 0.34, 0.12), smoothstep(0.24, 0.61, seed));
	if (UV2.y > 0.5) {
		float mote = max(0.0, 1.0 - length(UV * 2.0 - 1.0));
		ALBEDO = mix(plume, vec3(1.0, 0.8, 0.46), 0.48) * (1.4 + 1.4 * pressure);
		ALPHA = mote * brightness;
	} else {
		float u = abs(UV.x * 2.0 - 1.0);
		float v = UV.y;
		vec2 flow = vec2(seed, drift * 0.017);
		float smoke = texture(grain, UV * vec2(0.44, 0.84) + flow).r;
		float wisps = texture(grain, UV * vec2(1.28, 1.63) + flow * 1.55).r;
		float slats = 1.0 - smoothstep(0.15, 0.30, abs(fract(UV.x * 6.0) - 0.5));
		float bloom = (1.0 - smoothstep(0.0, 1.0, u)) * (1.0 - smoothstep(0.0, 0.92, v));
		float grille = (1.0 - smoothstep(0.0, 0.075, v)) * (1.0 - smoothstep(0.70, 0.75, u));
		float density = (0.14 + 0.28 * smoke + 0.16 * wisps) * (0.65 + 0.35 * fract(seed * 12.7));
		float haze = bloom * density * (0.78 + 0.50 * pressure);
		ALBEDO = plume * (haze * (0.70 + slats * 0.14) + grille * slats * 1.45);
		ALPHA = smoothstep(0.0, 0.018, v);
	}
}
