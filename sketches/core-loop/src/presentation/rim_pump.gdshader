shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Worn brass catches the light of the lamps below and the blue rotor behind it.
uniform sampler2D iron : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float sinkhole_mode = 0.0;

void fragment() {
	vec2 pits = texture(iron, UV).rg * 2.0 - 1.0;
	float wear = clamp(.8 + .45 * pits.x - .2 * pits.y, .45, 1.0);
	vec3 brass = COLOR.rgb * wear;
	vec3 n = normalize(NORMAL);
	float graze = pow(1.0 - max(0.0, dot(n, VIEW)), 2.0);
	float bounce = .16 + .42 * max(dot(n, vec3(-.42, -.65, .63)), 0.0);
	vec3 graze_tint = mix(vec3(.06, .34, .58), vec3(.24, .15, .07), sinkhole_mode);
	ALBEDO = brass;
	METALLIC = .46;
	ROUGHNESS = .76 - .4 * wear;
	EMISSION = COLOR.rgb * (1.0 - COLOR.a) * 4.0 + brass * bounce + graze_tint * graze * wear;
}
