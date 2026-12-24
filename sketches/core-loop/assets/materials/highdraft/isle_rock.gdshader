shader_type spatial;
render_mode diffuse_lambert_wrap, specular_disabled, cull_disabled, fog_disabled;

// The Hanging Isle and what is built on it. A player sees it first from more than a kilometre away with the sun behind it,
// so it takes light from the open sky all round, burns at its rim, and wears a thinner haze than the rest of the air.
uniform vec3 tint : source_color = vec3(1.0);
uniform float painted : hint_range(0.0, 1.0) = 1.0;
uniform float glow = 0.0;
uniform vec3 sky_light : source_color = vec3(0.62, 0.72, 0.90);
uniform vec3 low_sun : source_color = vec3(1.0, 0.66, 0.34);
// The height of the rim above the isle's own origin, and how far down the light of the rim reaches.
uniform float rim_y = 200.0;
uniform float rim_reach = 34.0;
uniform vec3 haze : source_color = vec3(0.94, 0.75, 0.56);
uniform float haze_per_m = 0.0002;

varying float up_m;
varying vec3 out_from_isle;
varying float away_m;

void vertex() {
	up_m = VERTEX.y;
	out_from_isle = NORMAL;
	away_m = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 stone = mix(vec3(1.0), COLOR.rgb, painted) * tint;
	// From afar the waterfall is part of the rock's mesh. Only it is painted bluer than it is red, and it falls white.
	if (painted > 0.5 && COLOR.r > 0.2 && COLOR.b > COLOR.r * 1.02) { stone = vec3(mix(0.72, 0.98, COLOR.g)); }
	float thin = exp(-away_m * haze_per_m);
	float at_rim = painted * smoothstep(rim_y - rim_reach, rim_y, up_m) * (1.0 - smoothstep(rim_y + 14.0, rim_y + 40.0, up_m));
	vec3 open_sky = sky_light * (0.30 + 0.16 * out_from_isle.y);
	ALBEDO = stone * thin;
	ROUGHNESS = 1.0;
	EMISSION = (stone * open_sky + stone * low_sun * at_rim * 0.75 + tint * glow) * thin + haze * (1.0 - thin) * 0.8;
}
