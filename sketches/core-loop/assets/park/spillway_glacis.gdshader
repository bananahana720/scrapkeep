shader_type spatial;

// The sloping apron and the vertical spill wall share deep contraction joints.
// Runoff and cool reflected light collect at the toe of each buttress.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D canyon : source_color, repeat_disable, filter_linear_mipmap;
varying vec3 position_m;
varying vec3 wall_normal;

void vertex() {
	position_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wall_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

// The dam backs onto solid high ground. Recess the view in the glazed bays
// without cutting a hole in the ground, the fight wall or its shadow.
vec4 skyline(vec3 eye, vec2 ray, float distance_m, float band) {
	vec2 contour = (eye.xy + ray * (distance_m + 445.0 - eye.z)) / distance_m;
	// Only the low cloud bank lives in the atlas. Ease over the last
	// third before the approaching camera looks up past the horizon.
	if (band == 0.0) {
		float high = max(0.0, contour.y - 0.18);
		contour.y -= high * high / (0.138 + high);
	}
	vec2 uv = (contour + vec2(1.20, 0.052)) / vec2(2.85, 0.356);
	uv.y = (band + clamp(1.0 - uv.y, 0.012, 0.988)) * 0.25;
	vec4 layer = texture(canyon, uv);
	layer.a *= 1.0 - smoothstep(0.455, 0.494, abs(uv.x - 0.5));
	return layer;
}

float spill_lip(float x, float centre, float width, float rise) {
	float end = max(abs(x - centre) - width, 0.0);
	return rise * (1.0 - smoothstep(0.0, 4.1, end));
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

	// A low, broken parapet between the raised outlet boxes. The concrete
	// and its seams remain legible when the player reaches the inclined face.
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 sight = p - eye;
	float reach = smoothstep(45.0, 110.0, sight.z) * smoothstep(611.0, 619.0, p.z);
	if (reach > 0.0) {
		vec2 ray = sight.xy / sight.z;
		vec2 at = eye.xy + ray * (638.0 - eye.z);
		float x = at.x;
		float sill = 6.5 + 0.041 * abs(x) + 2.0 * sin(0.071 * x);
		sill = max(sill, spill_lip(x, -86.0, 8.5, 47.0));
		sill = max(sill, spill_lip(x, -24.0, 8.1, 37.0));
		sill = max(sill, spill_lip(x, 28.1, 13.7, 39.0));
		sill = max(sill, spill_lip(x, 114.0, 10.3, 52.0));
		sill = max(sill, spill_lip(x, 0.0, 16.2, 27.0));
		sill = max(sill, spill_lip(x, 1.2, 6.3, 42.0));
		float crest = at.y - sill;
		// The penstock is fixed to the face, above the recessed outlets.
		float crown = 84.0 - 0.00058 * (x - 13.0) * (x - 13.0);
		float clearance = min(153.8 - abs(x), crown - at.y);
		float opening = smoothstep(-0.2, 0.17, min(crest, clearance));
		float mist = smoothstep(1.0, 9.0, at.y) * (1.0 - smoothstep(9.0, 39.0, at.y + 8.0 * wash.r));
		float trim = 1.0 - smoothstep(0.23, 0.60, abs(crest + 0.52));
		float light = smoothstep(0.13, 0.46, ray.y);
		vec4 sky = skyline(eye, ray, 2600.0, 0.0);
		vec4 far_rock = skyline(eye, ray, 1460.0, 1.0);
		vec4 middle = skyline(eye, ray, 735.0, 2.0);
		vec4 near_rock = skyline(eye, ray, 413.0, 3.0);
		vec3 blue = mix(vec3(1.31, 1.38, 1.39), vec3(0.63, 1.31, 1.72), smoothstep(0.09, 0.22, ray.y));
		float altitude = smoothstep(0.24, 0.58, ray.y);
		vec3 vault = mix(vec3(0.20, 0.48, 0.68), vec3(0.073, 0.20, 0.44), altitude);
		vec3 air = mix(sky.rgb * (blue + 0.27 * light), vault, 1.0 - sky.a * (1.0 - altitude));
		vec3 gorge = mix(air, far_rock.rgb, far_rock.a);
		gorge = mix(gorge, middle.rgb * vec3(1.03, 0.84, 0.83), middle.a);
		gorge = mix(gorge, near_rock.rgb * vec3(0.88, 0.68, 0.66), near_rock.a);
		gorge = mix(gorge, vec3(0.49, 0.77, 0.82), mist * (0.27 + 0.35 * weather.r));
		ALBEDO *= 1.0 - opening * reach;
		EMISSION += (vec3(0.39, 0.20, 0.073) * trim + vec3(0.072, 0.118, 0.15) * mist) * reach;
		EMISSION = mix(EMISSION, gorge, opening * reach);
		AO = mix(AO, 1.0, opening * reach);
	}
}
