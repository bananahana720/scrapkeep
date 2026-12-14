shader_type spatial;

// Steel launch deck. The original mesh carries the painted chevrons and edge caps.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
instance uniform float half_m = 13.0;
varying vec2 deck_m;
varying vec3 face;

void vertex() {
	deck_m = VERTEX.xz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

float band(float at, float half_width) {
	float aa = max(0.007, 0.75 * fwidth(at));
	return 1.0 - smoothstep(half_width - aa, half_width + aa, abs(at));
}

void fragment() {
	vec2 p = deck_m;
	float x = abs(p.x);
	vec3 n = normalize(face);
	vec3 cast = texture(erosion, p * 0.095 + 0.76).rgb;
	vec3 salt = texture(erosion, p * vec2(0.48, 0.21) + cast.r * 0.17).rgb;
	vec3 grain = texture(erosion, p * vec2(1.32, 0.76)).rgb;
	float key = smoothstep(-0.27, 0.86, dot(n, vec3(-0.42, 0.77, -0.47)));
	float arrow = smoothstep(0.20, 0.39, COLOR.r - COLOR.g) * smoothstep(0.38, 0.66, COLOR.r);
	float edge = smoothstep(0.49, 0.72, COLOR.g);
	float inset = min(3.34, half_m * 0.27);
	float rail = x - half_m + inset;
	float track = band(rail, min(0.84, 0.36 * inset));
	float runner = band(rail - min(0.96, 0.41 * inset), 0.092) + band(rail + min(0.93, 0.41 * inset), 0.092);
	float wear = smoothstep(0.33, 0.73, 0.41 * cast.r + 0.34 * salt.r + 0.25 * grain.g);
	float rust = smoothstep(0.49, 0.75, 0.55 * cast.r + 0.26 * salt.g + 0.19 * grain.r + 0.09 * track);
	vec3 steel = mix(vec3(0.048, 0.118, 0.139), vec3(0.245, 0.341, 0.36), wear);
	steel *= 0.68 + 0.94 * COLOR.r;
	steel = mix(steel, vec3(0.032, 0.044, 0.052), track * 0.74);
	steel = mix(steel, vec3(0.43, 0.187, 0.079), rust);
	vec2 pitch = vec2(4.46, 4.89);
	vec2 gap = (fract((p + vec2(2.23, 1.92)) / pitch) - 0.5) * pitch;
	float seam = max(band(gap.x, 0.034), band(gap.y, 0.028));
	float lip = max(band(gap.x + 0.061, 0.025), band(gap.y + 0.062, 0.024));
	float bolts = band(length(abs(gap) - vec2(0.21)), 0.069);
	steel *= (1.0 - 0.71 * seam + 0.45 * lip - 0.6 * bolts);
	float track_plate = band(fract((p.y + 0.4 * x) * 0.63) - 0.5, 0.16);
	float paint = max(arrow, 0.65 * track * track_plate);
	float scuff = smoothstep(0.29, 0.53, 0.60 * salt.g + 0.4 * grain.b);
	steel = mix(steel, vec3(1.0, 0.43, 0.048), paint * (0.51 + 0.49 * scuff));
	steel = mix(steel, vec3(0.84, 0.69, 0.43), max(runner, edge) * (0.62 + 0.38 * scuff));
	steel *= 0.94 + 0.62 * (grain.g - 0.43) + 0.52 * (salt.g - 0.47);
	// Salt catches in the seams. The far end keeps a polished wheel line.
	float shoulder = smoothstep(0.70, 0.91, x / half_m);
	float crust = smoothstep(0.46, 0.72, salt.g + 0.16 * (grain.b - 0.50));
	steel = mix(steel, vec3(0.35, 0.656, 0.586), 0.31 * shoulder * crust * (1.0 - paint));
	float skin = 0.015 * grain.b + 0.027 * salt.g + 0.021 * lip - 0.043 * seam;
	vec3 across = cross(dFdy(VERTEX), NORMAL);
	float area = dot(dFdx(VERTEX), across);
	vec3 tilt = (across * dFdx(skin) + cross(NORMAL, dFdx(VERTEX)) * dFdy(skin)) * sign(area) / max(abs(area), 0.0001);
	NORMAL = normalize(NORMAL - tilt * inversesqrt(1.0 + 4.0 * dot(tilt, tilt)));
	ALBEDO = steel;
	METALLIC = 0.38 - 0.25 * rust - 0.11 * paint;
	ROUGHNESS = clamp(0.29 + 0.28 * salt.g + 0.29 * rust - 0.09 * key, 0.25, 0.88);
	EMISSION = steel * (vec3(0.16, 0.23, 0.27) + key * vec3(0.12, 0.085, 0.042))
			+ paint * steel * 0.22 + vec3(0.008, 0.019, 0.024) * (1.0 - key);
}
