shader_type spatial;

// The sloping apron and the vertical spill wall share deep contraction joints.
// Runoff and cool reflected light collect at the toe of each buttress.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 position_m;
varying vec3 wall_normal;

void vertex() {
	position_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 p = position_m;
	vec3 n = normalize(wall_normal);
	vec2 face = vec2(p.x + 0.06 * p.z, p.y - 0.18 * p.z);
	vec3 weather = texture(erosion, face * vec2(0.025, 0.009)).rgb;
	vec3 wash = texture(erosion, face * vec2(0.134, 0.017) + weather.r * 0.095).rgb;
	vec3 grit = texture(erosion, (face + 0.04 * p.z) * 0.145).rgb;
	float bay = abs(fract(p.x / 44.0 + 0.5) - 0.5) * 44.0;
	float join = 1.0 - smoothstep(0.11, 0.43 + fwidth(bay), bay);
	float recess = 1.0 - smoothstep(2.5, 4.0, bay);
	float lip = smoothstep(3.69, 4.0, bay) * (1.0 - smoothstep(4.23, 4.69, bay));
	float seep = smoothstep(0.51, 0.81, 0.65 * weather.r + 0.35 * wash.r);
	float toe = 1.0 - smoothstep(2.0, 42.0, p.y + 5.0 * weather.g);
	float facing = smoothstep(-0.75, 0.6, dot(n, vec3(-0.62, 0.62, -0.45)));
	vec3 chalk = mix(vec3(0.29, 0.22, 0.19), vec3(0.84, 0.64, 0.42), weather.r);
	chalk = mix(chalk, vec3(0.17, 0.18, 0.17), seep);
	chalk *= max(0.12, 0.92 + 0.91 * (grit.g - 0.44) + 0.57 * (wash.g - 0.42));
	chalk = mix(chalk, vec3(0.096, 0.178, 0.204), toe * (0.52 + 0.30 * seep));
	chalk = mix(chalk, vec3(0.046, 0.089, 0.091), 0.84 * recess);
	chalk += vec3(0.37, 0.28, 0.17) * lip;
	chalk *= (0.57 + 0.55 * facing) * (1.0 - 0.62 * join);
	ALBEDO = chalk;
	float spray = 1.0 - smoothstep(4.0, 36.0, p.y + 7.0 * (weather.r - 0.5));
	EMISSION = chalk * vec3(0.16, 0.129, 0.071) + vec3(0.048, 0.137, 0.158) * spray * (0.61 + 0.71 * wash.r);
	ROUGHNESS = 0.83 - 0.27 * seep;
	AO = 1.0 - 0.43 * recess;
	AO_LIGHT_AFFECT = 0.42;
}
