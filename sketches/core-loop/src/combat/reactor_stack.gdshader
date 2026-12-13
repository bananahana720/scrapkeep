shader_type spatial;
uniform float charge = 0.0;
uniform vec4 ancient_light : source_color;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.72;
	float blue = step(COLOR.r * 1.8, COLOR.b) * step(COLOR.g * 1.4, COLOR.b);
	EMISSION = ancient_light.rgb * blue * (0.35 + 1.65 * charge);
}
