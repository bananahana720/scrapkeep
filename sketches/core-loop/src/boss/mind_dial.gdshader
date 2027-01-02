shader_type spatial;
render_mode diffuse_burley;
stencil_mode write, compare_always, 128;

uniform sampler2D wear : source_color, repeat_enable;
uniform vec3 pattern;
uniform vec4 stroke; // wind, strike, open, motion scale
uniform float energy;
uniform float overload;
uniform float race;
uniform float fallen; // 0 to 1: the arms hang down and the lamps are out
varying float lamp;
varying float light_up;

void vertex() {
	float tooth = UV2.y;
	float wind = stroke.x * stroke.x * stroke.w;
	float angle = 0.0;
	if (UV2.x > 1.5) {
		float shift = (pattern.x * tooth + sign(tooth) * pattern.y) * wind;
		angle = 0.46 * tooth + shift + tooth * (0.066 * stroke.y + 0.07 * stroke.z);
		float extension = pattern.z * wind + 0.55 * stroke.y - 0.88 * stroke.z;
		float end = UV2.x > 2.5 ? 1.0 : smoothstep(1.2, 4.9, VERTEX.y);
		VERTEX.y += end * extension;
		VERTEX.z -= end * 0.8 * stroke.y;
		float down = smoothstep(0.0, 1.0, fallen * 4.0 - min(3.0, 4.0 - abs(tooth)));
		angle = mix(angle, (tooth < 0.0 ? -1.0 : 1.0) * (PI - 0.12 - 0.17 * abs(tooth)), down);
		VERTEX.y -= end * 1.7 * down;
		VERTEX.z += 0.09 * tooth * down;
	} else if (UV2.x > 0.5) {
		angle = 2.4 - 4.8 * stroke.x - 2.4 * stroke.z + 0.35 * stroke.y - race;
	}
	mat2 twist = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	VERTEX.xy = twist * VERTEX.xy;
	NORMAL.xy = twist * NORMAL.xy;
	lamp = 1.0 - step(0.25, COLOR.a);
	light_up = smoothstep(0.18, 0.97, stroke.x + abs(tooth) * 0.16);
}

void fragment() {
	if (-VERTEX.z < 3.5) {
		discard;
	}
	vec3 alloy = COLOR.rgb * (0.72 + texture(wear, UV).r * 0.60);
	vec3 glow = mix(vec3(0.42, 0.75, 1.0), vec3(1.0, 0.15, 0.04), light_up);
	if (overload > 0.0) {
		float gold = step(COLOR.b, COLOR.r * 0.65);
		vec3 hot = mix(vec3(0.42, 0.012, 0.024), vec3(1.0, 0.54, 0.09), gold) * (0.65 + texture(wear, UV).r * 0.5);
		alloy = mix(hot, alloy, fallen);
		glow = mix(vec3(1.0, 0.53, 0.055), vec3(1.0, 0.022, 0.008), light_up);
	}
	glow = mix(glow, vec3(0.29, 1.0, 0.75), stroke.z);
	float shine = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.0);
	ALBEDO = alloy;
	METALLIC = 0.37;
	ROUGHNESS = 0.46;
	float power = 1.45 + energy * (light_up * 2.4 + stroke.y * 3.2);
	EMISSION = glow * (0.13 * shine + lamp * (overload > 0.0 ? overload : power)) * (1.0 - fallen);
}
