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
	vec3 plume = mix(vec3(0.19, 0.48, 0.66), vec3(1.0, 0.36, 0.085), step(0.38, seed));
	if (UV2.y > 0.5) {
		float mote = max(0.0, 1.0 - length(UV * 2.0 - 1.0));
		ALBEDO = mix(plume, vec3(1.0, 0.8, 0.46), 0.48) * (1.4 + 1.4 * pressure);
		ALPHA = mote * brightness;
	} else {
		float u = abs(UV.x * 2.0 - 1.0);
		float v = UV.y;
		float smoke = texture(grain, UV * vec2(0.44, 0.84) + vec2(seed, -drift * 0.017)).r;
		float slats = 1.0 - smoothstep(0.19, 0.26, abs(fract(UV.x * 6.0) - 0.5));
		float bloom = (1.0 - smoothstep(0.0, 1.0, u)) * (1.0 - smoothstep(0.0, 0.92, v));
		float grille = (1.0 - smoothstep(0.0, 0.075, v)) * (1.0 - smoothstep(0.70, 0.75, u));
		float haze = bloom * (0.36 + 0.38 * smoke) * (0.85 + 0.6 * pressure);
		ALBEDO = plume * (haze * (0.62 + slats * 0.25) + grille * slats * 2.1);
		ALPHA = smoothstep(0.0, 0.018, v);
	}
}
