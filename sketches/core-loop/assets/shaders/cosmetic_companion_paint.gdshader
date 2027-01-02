shader_type spatial;
stencil_mode write, compare_always, 128;
uniform vec4 paint_tint : source_color;
uniform float paint_roughness;
void fragment() {
	ALBEDO = COLOR.rgb * mix(vec3(1.0), paint_tint.rgb, COLOR.a);
	ROUGHNESS = paint_roughness;
}
