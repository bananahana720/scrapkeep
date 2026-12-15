shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform float wave = 1.0;
instance uniform float gain = 1.0;
instance uniform float banks = 24.0;
varying flat float ignition;

void vertex() {
	float distance_from_wreck = 2.0 * ceil(float(INSTANCE_ID) * 0.5) / banks;
	ignition = wave - 0.52 * distance_from_wreck;
}

void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float rise = UV.y - 0.63 - 0.085 * across;
	float power = smoothstep(0.0, 0.10, ignition);
	float flare = smoothstep(0.15, 0.24, ignition) * (1.0 - smoothstep(0.26, 0.48, ignition));
	float white = smoothstep(0.14, 0.23, ignition);
	float edge = max(across + abs(rise) * 0.85 - 0.89, abs(rise) - 0.125);
	float housing = 1.0 - smoothstep(0.0, 0.012, edge);
	float cell = abs(fract(3.0 * across + 0.5) - 0.5);
	float lens = (1.0 - smoothstep(0.36, 0.40, cell)) * (1.0 - smoothstep(-0.044, -0.032, edge));
	float halo = max(0.0, 1.0 - across * across - 2.7 * rise * rise) * (1.0 - smoothstep(0.82, 1.0, UV.y));
	float spread = halo * halo * (0.45 + 0.44 * flare);
	vec3 arc = mix(vec3(0.015, 0.55, 1.0), vec3(0.04, 0.82, 0.72), white);
	vec3 bulb = mix(arc, vec3(1.0, 0.96, 0.71), white);
	vec3 rim = mix(vec3(0.008, 0.040, 0.058), vec3(0.85, 0.43, 0.12), smoothstep(0.10, 0.12, rise));
	vec3 lamp = mix(rim, bulb * (1.2 + gain * 2.5), lens);
	ALBEDO = mix(arc * (1.4 + 1.5 * gain), lamp, housing) + vec3(1.35, 1.9, 1.85) * flare * gain * halo;
	ALPHA = power * max(housing, spread * gain);
}
