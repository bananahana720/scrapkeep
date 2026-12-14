shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D strata : repeat_enable, filter_linear_mipmap;
uniform vec3 skylight : source_color;
uniform vec3 sunlight : source_color;

varying vec3 rock_position;
varying vec3 rock_normal;

void vertex() {
	rock_position = VERTEX;
	rock_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// A continuous bed across each tower, with stone grain running down its flutes.
	vec2 face = vec2(rock_position.x + rock_position.z * 0.76, rock_position.y);
	vec3 grain = texture(strata, face * vec2(0.012, 0.017)).rgb;
	float bed = texture(strata, face * vec2(-0.035, 0.052)).g;
	float stone = smoothstep(0.0, 0.09, COLOR.r - COLOR.g);
	vec3 fracture = 0.06 + 1.6 * grain.ggg + 0.42 * grain.rgb + 0.35 * bed;
	vec3 rock = COLOR.rgb * mix(vec3(1.15), fracture, stone);
	float foot = 1.0 - smoothstep(-4.0, 70.0, rock_position.y);
	// The exposed crown catches the sun. The keel picks up light from the cloud sea.
	float direct = smoothstep(-0.26, 0.85, dot(rock_normal, vec3(-0.81, 0.46, -0.36)));
	vec3 fill = skylight * (1.12 + 0.72 * rock_normal.y);
	vec3 sun = sunlight * vec3(1.74, 1.45, 1.18) * direct;
	vec3 lit = rock * (fill + sun) + skylight * (0.02 + foot * 0.17);
	float distance_m = length(VERTEX);
	float near_face = (1.0 - smoothstep(60.0, 460.0, distance_m)) * (1.0 - direct);
	lit *= mix(vec3(1.0), vec3(0.43, 0.46, 0.62), near_face);
	float haze = 0.018 + 0.86 * smoothstep(360.0, 1570.0, distance_m);
	ALBEDO = mix(lit, mix(skylight, sunlight, 0.19), haze);
}
