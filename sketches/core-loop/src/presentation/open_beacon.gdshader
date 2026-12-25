shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Recessed warm-cream opening light: brighter warm cream in the centre, warmer and darker toward the rim.
uniform vec4 core_color : source_color = vec4(0.929, 0.816, 0.588, 1.0);
uniform vec4 edge_color : source_color = vec4(0.620, 0.390, 0.165, 1.0);
uniform float energy = 1.35;

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float dome = pow(ndv, 1.35);
	vec3 tint = mix(edge_color.rgb, core_color.rgb, smoothstep(0.05, 0.88, dome));
	ALBEDO = tint * mix(0.55, 1.0, dome);
	ROUGHNESS = 0.42;
	METALLIC = 0.0;
	EMISSION = tint * energy * mix(0.28, 1.05, dome);
}
