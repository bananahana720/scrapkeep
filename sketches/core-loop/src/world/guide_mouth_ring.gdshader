shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// World-lit weathered amber painted steel mouth ring for launchers.
// Samples the active world's real PBR iron/metal texture set (triplanar)
// and adds one thin glowing amber crest line so the mouth still reads at 60 m
// in the dark of World 2 while looking like a real machined ring up close.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic;
uniform vec4 paint_tint : source_color = vec4(0.95, 0.64, 0.16, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.72, 0.24, 1.0);
uniform float tile_metres = 2.4;
uniform float metallic_val = 0.44;
uniform float roughness_val = 0.68;
uniform float normal_strength = 0.85;
uniform float glow_energy = 1.65;
uniform float ring_radius = 3.5;

varying vec3 v_local_pos;
varying vec3 v_local_nrm;

void vertex() {
	v_local_pos = VERTEX;
	v_local_nrm = normalize(NORMAL);
}

vec3 triplanar_sample(sampler2D tex, vec3 p, vec3 n, float scale) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	vec3 cx = texture(tex, p.zy * scale).rgb;
	vec3 cy = texture(tex, p.xz * scale).rgb;
	vec3 cz = texture(tex, p.xy * scale).rgb;
	return cx * w.x + cy * w.y + cz * w.z;
}

void fragment() {
	float inv_tile = 1.0 / max(tile_metres, 0.25);
	vec3 tex_alb = triplanar_sample(albedo_tex, v_local_pos, v_local_nrm, inv_tile);
	float tex_rgh = triplanar_sample(rough_tex, v_local_pos, v_local_nrm, inv_tile).r;
	// Wear mask: brighter metal grain scrapes reveal raw steel beneath the amber paint.
	float luma = dot(tex_alb, vec3(0.2126, 0.7152, 0.0722));
	float wear = smoothstep(0.56, 0.82, luma);
	vec3 steel_raw = tex_alb * vec3(0.62, 0.60, 0.58);
	vec3 painted = mix(tex_alb * paint_tint.rgb * 1.45, paint_tint.rgb * 0.78, 0.48);
	ALBEDO = mix(painted, steel_raw, wear * 0.62);
	METALLIC = mix(metallic_val, 0.78, wear * 0.65);
	ROUGHNESS = clamp(mix(roughness_val * mix(0.75, 1.18, tex_rgh), 0.36, wear * 0.5), 0.24, 0.94);
	// Subtle procedural normal micro-relief from world's normal map.
	vec3 n_samp = triplanar_sample(normal_tex, v_local_pos, v_local_nrm, inv_tile);
	NORMAL_MAP = n_samp;
	NORMAL_MAP_DEPTH = normal_strength;
	// Single thin glowing amber seam on the outer upper rim crest for 60 m readability in dark World 2.
	float r = length(v_local_pos.xz);
	float crest = (1.0 - smoothstep(0.015, 0.055, abs(v_local_pos.y - 0.145)))
		* smoothstep(ring_radius - 0.48, ring_radius - 0.32, r)
		* (1.0 - smoothstep(ring_radius - 0.14, ring_radius - 0.02, r));
	EMISSION = glow_color.rgb * (crest * glow_energy * mix(1.0, 0.45, wear));
}
