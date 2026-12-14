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
		float glint = pow(edge, 3.0) + .38 * max(n.x, .0);
		lit = COLOR.rgb * (.027 + tip * tip * (1.16 + glint * 3.6));
		lit += vec3(.13, .71, .94) * glint * (1.0 - smoothstep(.0, .14, COLOR.a));
	} else {
		vec2 seam = bed.xz + bed.y * vec2(.42, -.69);
		float grain = texture(stone, seam / 18.0).r;
		float layer = bed.y + dot(bed.xz, vec2(.16, -.07)) + 1.7 * grain;
		float bands = texture(stone, vec2((seam.x + seam.y) / 38.0, layer / 12.0)).r;
		vec3 crust = COLOR.rgb * (.54 + grain + .78 * bands);
		float rim = .32 + .68 * max(dot(n, vec3(-.66, -.59, .42)), 0.0);
		vec3 cool = vec3(.035, .154, .28) * (.19 + .81 * rim);
		vec3 pools = vec3(1.18, .56, .21) * UV.x + vec3(.03, 1.38, 2.22) * UV.y;
		lit = crust * (cool + pools) + vec3(.0015, .0045, .008) * rim;
	}
	float haze = smoothstep(42.0, 443.0, dist);
	ALBEDO = mix(lit, vec3(.009, .023, .058), haze * .66);
}
