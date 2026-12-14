shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float clock = 0.0;

void fragment() {
	vec3 foam = vec3(0.48, 0.92, 1.0);
	vec3 deep = vec3(0.009, 0.07, 0.135);
	vec3 shallows = vec3(0.018, 0.39, 0.46);
	if (COLOR.r > 0.5) {
		float travel = UV.y * 12.0 - clock * 6.0;
		float striation = sin(UV.x * 31.0 + 1.3 * sin(travel + UV.x * 14.0));
		float ripple = sin(travel + striation + UV.x * 18.0);
		float lip = smoothstep(0.69, 0.97, max(abs(UV.x), UV.y));
		ALBEDO = mix(shallows, foam, 0.22 + 0.17 * striation + 0.16 * ripple + 0.47 * lip);
	} else {
		float radius = length(UV);
		float wave = sin(length(UV - vec2(0.46, 0.0)) * 27.0 - clock * 4.0 + sin(UV.y * 28.0));
		float reflection = sin(16.0 * UV.y + 0.45 * wave) + sin(38.0 * UV.x + clock * 2.0);
		vec3 water = mix(deep, shallows, 0.26 + 0.14 * wave + smoothstep(0.78, 1.0, radius) * 0.52);
		ALBEDO = mix(water, foam, smoothstep(1.73, 2.0, reflection) + 0.42 * smoothstep(0.94, 0.99, radius));
	}
}
