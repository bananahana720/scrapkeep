shader_type spatial;
stencil_mode write, compare_always, 128;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D decal_mask : source_color, filter_linear_mipmap;
uniform vec4 decal_tint : source_color;
uniform vec4 patch_tint : source_color = vec4(0.141176, 0.164706, 0.156863, 1.0);
uniform vec2 tile_size;
varying vec3 shell_position;
void vertex() { shell_position = VERTEX; }
void fragment() {
	vec2 uv = vec2(shell_position.x, -(shell_position.y + 0.48)) / tile_size + vec2(0.5);
	float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0) * step(0.35, shell_position.z);
	float patch = inside * step(length((uv - vec2(0.5)) * 2.0), 0.97);
	float ink = texture(decal_mask, clamp(uv, vec2(0.0), vec2(1.0))).a;
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	ALBEDO = mix(vec3(0.86, 0.94, 1.0), mix(patch_tint.rgb, decal_tint.rgb, ink), patch);
	ALPHA = mix(0.05 + edge * 0.22, 1.0, patch);
	ROUGHNESS = mix(0.32, 0.8, patch);
	SPECULAR = mix(0.08 + edge * 0.5, 0.08, patch);
}
