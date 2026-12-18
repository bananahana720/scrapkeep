shader_type spatial;

// A fan sheds blocks from its head (green) and washes out to fine sand
// along the ragged margins (red). Blue records the parent rock's iron tint.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bed : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 shelf;

void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shelf = p.xz + vec2(0.31, -0.17) * p.y;
}

void fragment() {
	vec2 drift = texture(erosion, shelf * 0.032).rg;
	vec2 plates = texture(erosion, (shelf + 0.56 * drift) * 0.084).rg;
	float gravel = texture(bed, shelf.yx * 0.161 + drift * 0.06).r;
	float sand = texture(erosion, shelf * 0.54).g;
	float shore = COLOR.r + 0.55 * (drift.r - 0.45) + 0.46 * (plates.r - 0.42) + 0.23 * (sand - 0.47);
	float deposit = smoothstep(0.16, 0.62, shore);
	float slab = smoothstep(0.39, 0.76, COLOR.g * 0.56 + plates.r * 0.67 + 0.28 * (drift.g - 0.47)) * deposit;
	float seam = (1.0 - smoothstep(0.21, 0.38, plates.g)) * slab;
	float fines = smoothstep(0.31, 0.79, drift.g + 0.44 * (plates.r - 0.44));
	vec3 clay = mix(vec3(0.31, 0.121, 0.059), vec3(0.78, 0.49, 0.24), fines);
	vec3 plate = mix(vec3(0.21, 0.086, 0.061), vec3(0.71, 0.219, 0.072), COLOR.b);
	vec3 colour = mix(clay, plate * (0.56 + plates.r), slab);
	float chips = (gravel - 0.40) * (1.0 - 0.81 * slab) * (0.64 + deposit);
	colour *= max(0.33, 1.0 + 1.05 * (plates.g - 0.47) + 0.58 * (sand - 0.46) + 1.34 * chips - 0.43 * seam);
	float height = 0.088 * chips + 0.14 * plates.g + 0.032 * sand + 0.075 * (slab - seam);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 across = cross(dy, NORMAL);
	float area = dot(dx, across);
	vec3 relief = (across * dFdx(height) + cross(NORMAL, dx) * dFdy(height)) * sign(area) / max(0.00001, abs(area));
	if (shore < 0.22 || COLOR.r < 0.054) {
		discard;
	}
	float taper = 1.0 - smoothstep(35.0, 124.0, length(VERTEX));
	NORMAL = normalize(NORMAL - relief * taper * inversesqrt(1.0 + 2.7 * dot(relief, relief)));
	// Grounded gravel/scree wear pad darkening at margins so rocks & plants seat into dirt.
	float margin_ao = mix(0.76, 1.0, smoothstep(0.22, 0.56, shore));
	ALBEDO = colour * margin_ao;
	EMISSION = colour * vec3(0.165, 0.096, 0.057) * margin_ao;
	ROUGHNESS = clamp(0.87 - 0.26 * slab - 0.18 * chips, 0.42, 0.96);
	SPECULAR = 0.30;
	AO = clamp((1.0 - 0.62 * seam) * margin_ao, 0.34, 1.0);
	AO_LIGHT_AFFECT = 0.60;
}
