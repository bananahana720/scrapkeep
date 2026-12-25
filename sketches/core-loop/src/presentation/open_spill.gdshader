shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Warm cream bounce light on faces turned toward the opened weak point; outward faces stay dark olive.
uniform vec3 open_pos = vec3(0.0);
uniform vec4 open_color : source_color = vec4(0.929, 0.816, 0.588, 1.0);
uniform vec4 dark_albedo : source_color = vec4(0.12, 0.19, 0.05, 1.0);
uniform float spill_energy = 0.95;
uniform float dark_energy = 0.04;

varying vec3 world_pos_v;
varying vec3 world_nrm_v;

void vertex() {
	world_pos_v = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm_v = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 to_open = normalize(open_pos - world_pos_v);
	float facing = smoothstep(-0.18, 0.55, dot(normalize(world_nrm_v), to_open));
	ALBEDO = mix(dark_albedo.rgb, open_color.rgb, facing);
	ROUGHNESS = 0.36;
	METALLIC = 0.0;
	EMISSION = mix(dark_albedo.rgb * dark_energy, open_color.rgb * spill_energy, facing);
}
