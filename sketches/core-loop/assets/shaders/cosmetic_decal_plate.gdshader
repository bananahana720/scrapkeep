shader_type spatial;
stencil_mode write, compare_always, 128;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D decal_mask : source_color, filter_linear_mipmap;
uniform vec4 decal_tint : source_color;
uniform vec4 patch_tint : source_color = vec4(0.141176, 0.164706, 0.156863, 1.0);
void fragment() {
	float ink = texture(decal_mask, UV).a;
	ALBEDO = mix(patch_tint.rgb, decal_tint.rgb, ink);
	ROUGHNESS = 0.8;
}
