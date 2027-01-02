shader_type spatial;
render_mode cull_disabled;
stencil_mode write, compare_always, 128;

// character_gear for cloth that has been in a fire. The alpha of gear_orm says how early a spot burns.

uniform sampler2D gear_colour : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D gear_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D gear_orm : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform float bump = 1.0;
uniform float burnt : hint_range(0.0, 1.0) = 0.0;

const vec3 SCORCHED = vec3(0.105, 0.052, 0.026);
const vec3 CHAR = vec3(0.012, 0.010, 0.009);
const vec3 ASH = vec3(0.30, 0.28, 0.26);

void fragment() {
	vec4 orm = texture(gear_orm, UV);
	float heat = orm.a * burnt;
	if (heat > 0.93) {
		discard;
	}
	vec3 cloth = texture(gear_colour, UV).rgb;
	cloth = mix(cloth, SCORCHED, smoothstep(0.16, 0.42, heat));
	cloth = mix(cloth, CHAR, smoothstep(0.42, 0.66, heat));
	ALBEDO = mix(cloth, ASH, smoothstep(0.87, 0.92, heat));
	NORMAL_MAP = texture(gear_normal, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.2;
	ROUGHNESS = mix(orm.g, 1.0, smoothstep(0.3, 0.6, heat));
	METALLIC = orm.b;
	RIM = smoothstep(0.62, 0.9, orm.g) * (1.0 - orm.b) * 0.22 * (1.0 - smoothstep(0.2, 0.5, heat));
	RIM_TINT = 0.6;
}
