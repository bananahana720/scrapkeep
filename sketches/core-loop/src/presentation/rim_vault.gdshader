shader_type spatial;
render_mode unshaded, fog_disabled;

// The underside is in the shadow of the quarry. Both channels of raking light
// are baked against the actual stone, so a distant lamp survives shadow LODs.
uniform sampler2D stone : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 bed;

void vertex() {
	bed = VERTEX;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	float dist = length(VERTEX);
	vec3 lit;
	if (COLOR.a < .5) {
		// Light travels out along the growth axis and catches the thin edges.
		float tip = 1.0 - smoothstep(.0, .43, COLOR.a);
		float glint = pow(edge, 2.6) + .45 * max(n.x, .0);
		lit = COLOR.rgb * (.048 + tip * tip * (1.42 + glint * 4.1));
		lit += vec3(.16, .78, .98) * glint * (1.0 - smoothstep(.0, .18, COLOR.a));
	} else {
		vec2 seam = bed.xz + bed.y * vec2(.42, -.69);
		float grain = texture(stone, seam / 18.0).r;
		float layer = bed.y + dot(bed.xz, vec2(.16, -.07)) + 1.7 * grain;
		float bands = texture(stone, vec2((seam.x + seam.y) / 38.0, layer / 12.0)).r;
		vec3 crust = COLOR.rgb * (.62 + grain + .84 * bands);
		float rim = .36 + .64 * max(dot(n, vec3(-.66, -.59, .42)), 0.0);
		vec3 cool = vec3(.062, .165, .285) * (.26 + .74 * rim) + vec3(.048, .026, .016) * max(-n.y, 0.0);
		vec3 pools = vec3(1.36, .66, .24) * UV.x + vec3(.06, 1.52, 2.38) * UV.y;
		lit = crust * (cool + pools) + vec3(.004, .006, .010) * rim;
	}
	float haze = smoothstep(42.0, 443.0, dist);
	ALBEDO = mix(lit, vec3(.036, .038, .060), haze * .62);
}
