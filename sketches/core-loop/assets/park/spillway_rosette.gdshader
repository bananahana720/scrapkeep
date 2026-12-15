shader_type spatial;
render_mode cull_disabled;

global uniform float water_flow_scale;
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 plane;
varying vec3 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = TIME * water_flow_scale * 2.2 + point.x * 0.56 + point.z * 0.33;
	// Succulent pads share an inflexible joint. Only the reeds and vines bend.
	VERTEX.xz += step(0.5, COLOR.a) * UV.y * UV.y * vec2(0.089 * sin(gust), 0.056 * cos(gust * 1.57));
	plane = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	float roll = smoothstep(0.18, 0.94, dot(normalize(plane), vec3(-0.5, 0.73, -0.45)));
	float side = abs(UV.x * 2.0 - 1.0);
	float rim = smoothstep(0.88, 1.0, side);
	float aa = fwidth(side);
	float vein = 1.0 - smoothstep(0.025, 0.06 + aa, side);
	float blades = sin(side * 35.0 - 9.0 * UV.y) * (1.0 - smoothstep(0.025, 0.11, aa));
	vec3 speckle = texture(erosion, vec2(point.x + 0.8 * point.z, point.y + 0.23 * point.z) * 0.65).rgb;
	vec3 leaf = COLOR.rgb * (0.72 + 0.45 * roll + 1.04 * (speckle.g - 0.42) + 0.094 * blades);
	leaf += vec3(0.134, 0.119, 0.036) * (rim + vein * 0.75) * UV.y;
	if (COLOR.a < 0.5) {
		vec2 scales = UV * vec2(5.0, 7.0);
		scales.x += 0.5 * mod(floor(scales.y), 2.0);
		float spot = 1.0 - smoothstep(0.033, 0.13 + aa, length(fract(scales) - 0.5));
		leaf = COLOR.rgb * (0.66 + 0.67 * roll + 0.58 * speckle.g);
		leaf += vec3(0.46, 0.34, 0.17) * spot * (1.0 - smoothstep(0.04, 0.16, aa));
	}
	if (UV.x > 1.5) {
		// Low mats fill the crevices between the individual shoots.
		leaf *= 0.14 + 1.28 * speckle.g + 0.47 * speckle.b;
	}
	ALBEDO = leaf;
	EMISSION = leaf * (0.12 + 0.57 * UV.y + 0.22 * roll);
	ROUGHNESS = 0.49;
	SPECULAR = 0.31;
}
