shader_type spatial;
render_mode cull_disabled;

uniform sampler2D erosion : source_color, repeat_enable, filter_linear_mipmap;
varying vec3 cliff;
varying vec3 outward;

void vertex() {
	cliff = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	outward = MODEL_NORMAL_MATRIX * NORMAL;
}

#include "res://assets/shaders/chase_clearance.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && chase_cut(VERTEX, VIEW_MATRIX, FRAGCOORD.xy)) { discard; }
	vec3 n = normalize(outward);
	vec3 p = cliff;
	float range_m = length(CAMERA_POSITION_WORLD - p);
	vec2 shelf = vec2(p.x - 0.31 * p.z, p.z + 0.27 * p.x);
	vec3 fold = texture(erosion, shelf * 0.0021).rgb;
	vec3 eddy = texture(erosion, shelf.yx * 0.0073 + 0.41).rgb;
	// Match flume_canyon.gdshaderinc dipping terracotta/cream strata and desert varnish.
	vec3 dip = vec3(0.115, 1.0, -0.068);
	float bed = dot(p, dip) + 21.0 * fold.r + 9.5 * eddy.r;
	float side = smoothstep(0.25, 0.85, abs(n.x));
	vec2 wall = vec2(mix(p.x, p.z, side), bed);
	vec3 grit = texture(erosion, wall * vec2(0.014, 0.028)).rgb;
	vec3 chip = texture(erosion, wall * vec2(0.038, 0.058) + vec2(fold.g, grit.r) * 0.18).rgb;

	float layer = bed * 0.16 + 0.19 * sin(bed * 0.38 + fold.r * 3.1) + 0.16 * grit.r;
	float width = fwidth(layer);
	float edge = abs(fract(layer + 0.5) - 0.5);
	float cleft = (1.0 - smoothstep(0.014, 0.055 + width, edge)) * (1.0 - smoothstep(0.08, 0.36, width));
	float lip = smoothstep(0.54, 0.94, cos((layer - 0.08) * TAU));

	// Break up smooth vertical rim silhouettes with vertical joint ribs and desert varnish streaks.
	float wall_u = mix(p.x, p.z, side);
	float rib_noise = texture(erosion, vec2(wall_u * 0.012 + fold.b * 0.15, p.y * 0.003)).g;
	float varnish = smoothstep(0.46, 0.82, 0.62 * grit.r + 0.38 * eddy.g);
	float mineral = 0.5 + 0.5 * sin(bed * 0.24 + fold.r * 4.4 + 0.58 * sin(bed * 0.47));
	float cream_band = smoothstep(0.60, 0.76, mineral + chip.g * 0.12) * (1.0 - smoothstep(0.83, 0.96, mineral));
	float dark_band = smoothstep(0.58, 0.88, 1.0 - mineral);
	float cap_ledge = smoothstep(0.62, 0.92, smoothstep(140.0, 290.0, p.y + 42.0 * fold.b) * 0.7 + chip.r * 0.3);

	vec3 oxide = mix(vec3(0.245, 0.068, 0.042), vec3(0.64, 0.225, 0.108), mineral);
	vec3 stone = mix(oxide, vec3(0.92, 0.71, 0.49), cream_band * (0.45 + 0.5 * fold.r));
	stone = mix(stone, vec3(0.76, 0.56, 0.40), cap_ledge * 0.28);
	stone = mix(stone, vec3(0.14, 0.052, 0.036), dark_band * 0.32);
	stone = mix(stone, vec3(0.105, 0.058, 0.062), varnish * 0.34);
	stone *= max(0.18, 0.82 + 0.24 * lip + 0.14 * rib_noise - 0.48 * cleft + 0.65 * (chip.g - 0.46));

	// Cool umber-slate shadow (no purple/rose wash) and warm sandstone sunlit face.
	float light = smoothstep(-0.55, 0.68, dot(n, vec3(-0.54, 0.66, -0.52)));
	vec3 lit = mix(stone * vec3(0.46, 0.48, 0.52), stone * vec3(1.12, 1.02, 0.90), light);
	// Restrained distant aerial depth so strata remain crisp instead of pink haze blobs.
	float air = clamp(smoothstep(480.0, 1650.0, range_m) * 0.28, 0.0, 0.28);
	vec3 haze = mix(vec3(0.44, 0.49, 0.55), vec3(0.78, 0.62, 0.48), light);
	ALBEDO = mix(lit, haze, air);
	EMISSION = lit * vec3(0.10, 0.08, 0.06) * (1.0 - air) + haze * air * 0.38;
	ROUGHNESS = 0.88 + 0.08 * chip.g;
	SPECULAR = 0.22;
	vec3 rise = dip - n * dot(dip, n);
	NORMAL = normalize(NORMAL + mat3(VIEW_MATRIX) * (rise * sin((layer - 0.04) * TAU) * (0.16 + 0.24 * lip) + vec3(0.0, 0.0, 0.0)));
}
