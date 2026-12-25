shader_type spatial;

// Crosscuts in the adobe liners become mineral seams in a natural wash.
// Their local X axis is across the flow, even on yawed and sloping runs.
uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bed : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool concrete = false;
instance uniform float bank_m = 18.0;
const float RELIEF_BIAS = 2.0;
varying vec3 point;
varying vec2 run;
varying vec3 outward;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	run = VERTEX.xz;
	outward = MODEL_NORMAL_MATRIX * NORMAL;
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut_ridden(VERTEX, NORMAL, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(outward);
	vec2 p = point.xz + point.y * vec2(0.36, -0.23);
	vec3 cloud = texture(erosion, p * 0.015).rgb;
	vec2 slip = run + vec2(0.14 * point.y, 0.08 * point.y);
	vec3 ribs = texture(erosion, slip * vec2(0.165, 0.036) + 0.23 * cloud.rg).rgb;
	vec3 crust = texture(erosion, p * 0.093 + vec2(cloud.r, ribs.r) * 0.17).rgb;
	vec3 grit = texture(erosion, p.yx * 0.51).rgb;
	float chips = texture(bed, p * 0.117 + cloud.rg * 0.057).r;
	float taper = 1.0 - smoothstep(55.0, 175.0, length(VERTEX));
	float toe = abs(run.x) / bank_m;
	float bank = max(smoothstep(0.45, 0.94, toe), 1.0 - smoothstep(0.48, 0.93, n.y));
	float current = abs(run.x + 3.7 * sin(run.y * 0.081 + cloud.g) + 3.0 * (ribs.r - 0.49)) / bank_m;
	float feed = 1.0 - smoothstep(0.11, 0.59, current + 0.27 * (crust.r - 0.53));
	float salt = (1.0 - smoothstep(0.018, 0.15, abs(current - 0.48 + 0.12 * ribs.g))) * (0.4 + 0.60 * crust.g);
	float crease = 1.0 - smoothstep(0.23, 0.40, crust.g + 0.29 * (grit.r - 0.44));
	vec3 sand = mix(vec3(0.56, 0.274, 0.149), vec3(0.84, 0.56, 0.285), smoothstep(0.21, 0.77, cloud.r));
	float silt = smoothstep(0.20, 0.76, 0.84 * ribs.r + 0.16 * cloud.b);
	vec3 stone = mix(vec3(0.241, 0.067, 0.043), vec3(0.67, 0.245, 0.109), silt);
	vec3 colour = mix(sand, stone, bank);
	if (concrete) {
		float phase = run.y / 7.24 + 0.014 * (crust.g - 0.5);
		float joint = abs(fract(phase + 0.5) - 0.5);
		float gap = (1.0 - smoothstep(0.001, 0.012 + fwidth(phase), joint)) * taper;
		float edge = 1.0 - smoothstep(0.27, 0.46, abs(abs(run.x) - (bank_m - 1.64)));
		vec3 pour = mix(vec3(0.28, 0.198, 0.162), vec3(0.68, 0.535, 0.36), silt);
		colour = mix(pour, mix(stone, sand, cloud.g), 0.47 * crust.r);
		colour = mix(colour, vec3(0.066, 0.168, 0.175), 0.83 * edge * (0.33 + crust.g));
		colour *= 1.0 - gap * 0.62;
	}
	colour = mix(colour, COLOR.rgb, 0.23);
	colour *= 1.0 - 0.33 * feed;
	colour += vec3(0.22, 0.163, 0.089) * salt;
	colour *= max(0.23, 0.92 + 0.85 * (crust.g - 0.41) + 0.71 * (grit.g - 0.46) - 0.44 * crease);
	colour *= max(0.36, 1.0 + (0.63 + 1.2 * feed) * (chips - 0.40));
	float key = smoothstep(-0.42, 0.88, dot(n, vec3(-0.58, 0.67, -0.44)));
	ALBEDO = colour;
	EMISSION = colour * vec3(0.23, 0.144, 0.094) * (0.53 + 0.61 * key);
	SPECULAR = 0.29;
	ROUGHNESS = 0.84 - 0.21 * feed + 0.19 * (grit.r - 0.5);
	AO = 1.0 - 0.47 * crease;
	AO_LIGHT_AFFECT = 0.4;
	// The slope below is one value per 2 x 2 pixels, so detail as fine as a pixel turns into blocks that crawl with the
	// screen. The relief reads the same places from a mip four pixels wide.
	float soft_ribs = texture(erosion, slip * vec2(0.165, 0.036) + 0.23 * cloud.rg, RELIEF_BIAS).r;
	float soft_crust = texture(erosion, p * 0.093 + vec2(cloud.r, soft_ribs) * 0.17, RELIEF_BIAS).g;
	vec2 soft_grit = texture(erosion, p.yx * 0.51, RELIEF_BIAS).rg;
	float soft_chips = texture(bed, p * 0.117 + cloud.rg * 0.057, RELIEF_BIAS).r;
	float soft_crease = 1.0 - smoothstep(0.23, 0.40, soft_crust + 0.29 * (soft_grit.r - 0.44));
	float height = 0.069 * soft_chips + 0.11 * soft_crust + 0.04 * soft_grit.g + 0.074 * soft_ribs - 0.026 * soft_crease;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 across = cross(dy, NORMAL);
	float area = dot(dx, across);
	vec3 relief = (across * dFdx(height) + cross(NORMAL, dx) * dFdy(height)) * sign(area) / max(0.00001, abs(area));
	NORMAL = normalize(NORMAL - relief * taper * inversesqrt(1.0 + 3.4 * dot(relief, relief)));
}
