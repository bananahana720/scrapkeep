shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 arc_color : source_color = vec3(0.78, 0.94, 1.0);
uniform vec3 body_color : source_color = vec3(0.18, 0.32, 0.36);
uniform float emissive_energy = 2.4;
uniform bool reduce_flashes = false;

void fragment() {
	float spd = reduce_flashes ? 1.2 : 7.5;
	float wave = 0.68 + 0.32 * sin(UV.x * 25.13 + TIME * spd);
	ALBEDO = body_color;
	ROUGHNESS = 0.34;
	METALLIC = 0.58;
	EMISSION = arc_color * emissive_energy * wave;
}
