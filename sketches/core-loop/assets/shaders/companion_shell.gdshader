shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
stencil_mode write, compare_always, 128;

// The hull of SPIL-9 wears pictures of its own (tools/tripo/bring.py makes them). Its green enamel takes the paint
// the player chose, or the blue-green of the parts seated on it; the cream corners, the brass, the rubber and the eye keep their colours, and every chip stays a chip.
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
// Red: shade in the folds. Green: roughness. Blue: metal.
uniform sampler2D stuff : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 paint_tint : source_color;
uniform float paint_roughness = 0.8;
// How bright the clean enamel is in the picture, and above which brightness green is glass.
const float ENAMEL = 0.105;
const float GLASS = 0.3;

void fragment() {
	vec3 col = texture(picture, UV).rgb;
	vec3 how = texture(stuff, UV).rgb;
	float enamel = smoothstep(0.2, 0.45, (col.g - max(col.r, col.b)) / max(col.g, 0.001)) * (1.0 - smoothstep(GLASS * 0.8, GLASS, col.g));
	ALBEDO = mix(col, paint_tint.rgb * min(col.g / ENAMEL, 1.3), enamel);
	NORMAL_MAP = texture(relief, UV).rgb;
	ROUGHNESS = mix(how.g, paint_roughness, enamel);
	METALLIC = how.b * (1.0 - enamel);
	AO = how.r;
	AO_LIGHT_AFFECT = 0.5;
}
