shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// A covered walk right round the isle's rim with a lamp in every bay. UV is metres along the rim and metres up.
uniform vec3 lamp : source_color = vec3(1.0, 0.66, 0.26);
uniform vec3 wood : source_color = vec3(0.17, 0.09, 0.06);
uniform float bay_m = 9.0;
uniform float tall_m = 9.0;
uniform vec3 haze : source_color = vec3(0.94, 0.75, 0.56);
uniform float haze_per_m = 0.0002;

varying float away_m;

void vertex() {
	away_m = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float px = max(fwidth(UV.x), 0.001);
	float bay = floor(UV.x / bay_m);
	float in_bay = abs(UV.x - (bay + 0.5) * bay_m);
	float open = 1.0 - smoothstep(bay_m * 0.38 - px * 0.5, bay_m * 0.38 + px * 0.5, in_bay);
	open = mix(open, 0.76, smoothstep(bay_m * 0.3, bay_m, px));
	open *= smoothstep(0.10, 0.16, UV.y / tall_m) * (1.0 - smoothstep(0.80, 0.86, UV.y / tall_m));
	float flicker = 0.92 + 0.08 * sin(TIME * 1.7 + bay * 2.4);
	float thin = exp(-away_m * haze_per_m);
	ALBEDO = mix(wood, lamp * 1.9 * flicker, open) * thin + haze * (1.0 - thin) * 0.8;
}
