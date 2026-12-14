shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Worn brass catches the light of the lamps below and the blue rotor behind it.
uniform sampler2D iron : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec3 local;
varying vec3 plane;

void vertex() {
	local = VERTEX;
	plane = abs(NORMAL);
}

void fragment() {
	vec2 uv = plane.y > max(plane.x, plane.z) ? local.xz : (plane.x > plane.z ? local.zy : local.xy);
	vec2 pits = texture(iron, uv * .31).rg * 2.0 - 1.0;
	float wear = clamp(.8 + .45 * pits.x - .2 * pits.y, .45, 1.0);
	vec3 brass = COLOR.rgb * wear;
	vec3 n = normalize(NORMAL);
	float graze = pow(1.0 - max(0.0, dot(n, VIEW)), 2.0);
	float bounce = .16 + .42 * max(dot(n, vec3(-.42, -.65, .63)), 0.0);
	ALBEDO = brass;
	METALLIC = .46;
	ROUGHNESS = .76 - .4 * wear;
	EMISSION = brass * bounce + vec3(.06, .34, .58) * graze * wear;
}
