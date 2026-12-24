shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D grain : repeat_enable;
uniform float drift;
uniform float pressure;
uniform float pit;
varying float brightness;

void vertex() {
	float seed = UV2.x;
	brightness = 1.0;
	if (UV2.y > 0.5) {
		float speed = fract(seed * 31.7);
		float phase = fract(seed + drift * (0.018 + 0.055 * speed));
		VERTEX.y = mix(0.5, 34.0, phase);
		VERTEX.x += sin(phase * 8.0 + seed * 19.2) * 1.9;
		vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		eye.xy += (UV * 2.0 - 1.0) * vec2(0.045, 0.05 + speed * 0.22);
		POSITION = PROJECTION_MATRIX * eye;
		brightness = smoothstep(3.0, 9.0, -eye.z) * sin(phase * PI) * (0.22 + 0.85 * speed);
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	float seed = UV2.x;
	vec3 cool_plume = vec3(0.18, 0.44, 0.56);
	vec3 furnace_plume = vec3(0.90, 0.32, 0.11);
	vec3 ember_haze = vec3(0.36, 0.11, 0.045);
	vec3 plume = mix(cool_plume, furnace_plume, smoothstep(0.24, 0.61, seed));
	if (UV2.y < -0.5) {
		float edge = sin(PI * UV.x);
		float haze = texture(grain, UV * 0.55 + vec2(seed, drift * 0.012)).r;
		ALBEDO = mix(vec3(0.42, 0.69, 0.85), furnace_plume, pit);
		// Near the eye a shaft would be a white sheet over the whole fight. It thins out there.
		float away = smoothstep(9.0, 34.0, length(VERTEX));
		ALPHA = edge * edge * away * (0.10 + 0.14 * haze) * (1.0 - smoothstep(0.0, 1.0, UV.y));
	} else if (UV2.y > 0.5) {
		float mote = max(0.0, 1.0 - length(UV * 2.0 - 1.0));
		ALBEDO = mix(plume, vec3(1.0, 0.72, 0.32), 0.62) * (1.7 + 1.6 * pressure);
		ALPHA = mote * brightness;
	} else {
		float u = abs(UV.x * 2.0 - 1.0);
		float v = UV.y;
		vec2 flow = vec2(seed, drift * 0.022);
		float smoke = texture(grain, UV * vec2(0.46, 0.88) + flow).r;
		float wisps = texture(grain, UV * vec2(1.32, 1.65) + flow * 1.6).r;
		float slats = 1.0 - smoothstep(0.15, 0.30, abs(fract(UV.x * 6.0) - 0.5));
		float side_fade = pow(max(0.0, 1.0 - smoothstep(0.0, 0.98, u)), 1.5);
		float bloom = side_fade * (1.0 - smoothstep(0.0, 0.94, v));
		float grille = (1.0 - smoothstep(0.0, 0.08, v)) * (1.0 - smoothstep(0.65, 0.82, u));
		float density = (0.16 + 0.32 * smoke + 0.20 * wisps) * (0.65 + 0.35 * fract(seed * 12.7));
		float haze = bloom * density * (0.85 + 0.55 * pressure);
		// Feather furnace haze inside the beam envelope so zero hard quad edges appear.
		float wall_haze = side_fade * (1.0 - smoothstep(0.0, 0.92, v)) * (0.24 + 0.42 * smoke) * (0.65 + 0.55 * pressure);
		ALBEDO = plume * (haze * (0.72 + slats * 0.14) + grille * slats * 1.35) + ember_haze * wall_haze;
		ALPHA = smoothstep(0.0, 0.028, v);
	}
}
