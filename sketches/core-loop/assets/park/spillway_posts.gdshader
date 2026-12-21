shader_type spatial;

// The same local profiles and grapple points survive both detail levels.
// Salt bands, flutes and growth rings are registered to the foot of each post.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
uniform int growth = 0; // sandstone, saguaro, timber
varying vec3 point;
varying vec3 side;
varying vec3 local;
varying vec3 weather;

void vertex() {
	local = VERTEX;
	vec3 foot = MODEL_MATRIX[3].xyz;
	float phase = fract(dot(fract(foot.xz * vec2(0.049, 0.077)), vec2(16.319, 7.351)));
	float far_m = length(CAMERA_POSITION_WORLD - foot);
	weather = vec3(phase, smoothstep(93.0, 420.0, far_m), 1.0 - smoothstep(680.0, 1120.0, far_m));
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	side = MODEL_NORMAL_MATRIX * NORMAL;
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(side);
	vec2 wall = point.xy + vec2(0.72, -0.18) * point.z;
	float seed = weather.x;
	vec3 bed = texture(erosion, wall * vec2(0.129, 0.21) + seed).rgb;
	vec3 mineral = texture(erosion, wall * 0.613 + 0.13 * bed.rr).rgb;
	float h = local.y + (0.43 + 0.049 * local.y) * (bed.r - 0.47) + 0.28 * (mineral.r - 0.39);
	float light = smoothstep(-0.18, 0.90, dot(n, vec3(-0.54, 0.728, -0.41)));
	float slope = smoothstep(0.20, 0.88, n.y);
	float toe = smoothstep(-0.37, 1.46, h);
	vec3 col;
	if (growth == 0) {
		// Uneven cross bedding and a single undercut cap.
		float vein = sin(h * (1.87 + 1.51 * seed) + seed * 23.0 + sin(point.x * 0.53 + point.z * 0.27));
		float quartz = smoothstep(0.59, 0.985, vein) * (0.17 + 0.35 * bed.g);
		float break_m = h - 6.81 + 0.19 * local.x - 0.15 * local.z + seed;
		float spit = 1.0 - smoothstep(0.015, 0.36 + fwidth(break_m), abs(break_m));
		col = mix(vec3(0.321, 0.088, 0.052), vec3(0.614, 0.246, 0.128), 0.7 * bed.g + 0.3 * seed);
		col = mix(col, vec3(0.864, 0.526, 0.287), quartz + 0.32 * slope);
		col *= 1.0 - 0.45 * spit;
	} else {
		float rib = atan(local.z, local.x + 0.0003) * (growth == 1 ? 13.0 : 9.0);
		float flute = 0.5 + 0.5 * cos(rib + 0.38 * local.y + 0.24 * bed.g);
		float groove = (1.0 - smoothstep(0.04, 0.21, flute)) * (1.0 - weather.y);
		if (growth == 1) {
			vec3 sage = mix(vec3(0.037, 0.112, 0.126), vec3(0.19, 0.416, 0.209), seed);
			col = mix(sage * 0.49, sage, 0.36 * flute + 0.64 * smoothstep(0.0, 7.91, h));
			col = mix(col, vec3(0.715, 0.776, 0.254), slope * 0.62 + 0.116 * flute * light);
			col = mix(col, vec3(0.962, 0.263, 0.08), smoothstep(8.2, 9.0, h) * smoothstep(0.48, 0.76, seed));
		} else {
			col = mix(vec3(0.122, 0.061, 0.038), vec3(0.55, 0.213, 0.067), 0.51 * flute + 0.49 * bed.g);
			col = mix(col, vec3(0.077, 0.108, 0.125), smoothstep(0.0, 0.45, COLOR.b - COLOR.r + 0.13));
			col = mix(col, vec3(0.82, 0.54, 0.31), slope * 0.69);
		}
		col *= 1.0 - 0.54 * groove;
	}
	col *= (0.58 + 0.42 * toe) * max(0.39, 0.97 + 0.76 * (mineral.g - 0.44) + 0.53 * (bed.g - 0.45));
	float air = 0.39 * weather.y + 0.18 * (1.0 - weather.z);
	ALBEDO = col * (1.0 - air);
	EMISSION = mix(col * vec3(0.294, 0.196, 0.141) * (0.52 + light), vec3(0.31, 0.42, 0.522), air);
	ROUGHNESS = 0.74 + 0.16 * bed.g;
	AO = 0.62 + 0.38 * toe;
}
