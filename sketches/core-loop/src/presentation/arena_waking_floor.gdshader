shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D tex_tone : source_color, repeat_enable;
uniform sampler2D tex_grain : source_color, repeat_enable;
uniform vec4 base_color : source_color;
uniform vec4 seam_color : source_color;
uniform float panel_pitch = 8.0;
uniform float seam_width = 0.10;
uniform vec4 pressure; // wind-up, recoil, fracture, exposed
uniform float energy = 1.0;
varying vec3 local_at;

void vertex() {
	local_at = VERTEX;
}

void fragment() {
	vec2 p = local_at.xz;
	float radius = length(p);
	float angle = atan(p.y, p.x);
	float ring = abs(mod(radius + panel_pitch * 0.5, panel_pitch) - panel_pitch * 0.5);
	float spoke = abs(sin(angle * 6.0)) * radius / 6.0;
	float edge = min(ring, spoke);
	float aa = max(fwidth(edge), 0.025);
	float seam = 1.0 - smoothstep(seam_width, seam_width + aa, edge);
	float bevel = 1.0 - smoothstep(0.015, 0.08 + aa, abs(edge - seam_width - 0.065));
	float tone = texture(tex_tone, p * 0.035).r;
	float grain = texture(tex_grain, p * 0.4).r;
	float oil = 1.0 - smoothstep(0.04, 0.62 + 0.75 * tone, edge);
	// Recessed bus bars and paired studs on the edge of each cast plate.
	float socket = length(vec2(spoke - 0.47, ring - 0.44));
	float bolt = 1.0 - smoothstep(0.06, 0.10 + aa, socket);
	float bar = (1.0 - smoothstep(0.055, 0.08 + aa, spoke)) * smoothstep(0.36, 0.64, ring);
	float key = (1.0 - smoothstep(0.12, 0.18 + aa, ring)) * (1.0 - smoothstep(0.14, 0.22 + aa, abs(spoke - 0.91)));
	float relief = 1.0 - smoothstep(0.0, 0.08 + aa, abs(radius - 8.48));
	vec3 plate = base_color.rgb * (0.72 + tone * 0.30 + grain * 0.14);
	plate *= 1.0 - oil * 0.28 - 0.3 * (1.0 - smoothstep(2.0, 5.0, radius));
	plate += vec3(0.14, 0.17, 0.19) * bevel;
	plate = mix(plate, vec3(0.38, 0.19, 0.07), max(relief, key));
	ALBEDO = mix(plate, seam_color.rgb, max(seam * 0.83, bolt * 0.78));
	ROUGHNESS = mix(0.54 + grain * 0.25, 0.88, seam);
	METALLIC = 0.25 + 0.25 * max(bevel, bolt);

	// Wind-up draws a focused electric-cyan wave inward along conduits; slam blasts incandescent amber outward.
	float intake_r = 1.0 - pressure.x;
	float intake = smoothstep(intake_r - 0.14, intake_r + 0.04, radius / 36.0)
		* (1.0 - smoothstep(intake_r + 0.04, intake_r + 0.28, radius / 36.0));
	float intake_ring = 1.0 - smoothstep(0.0, 1.9, abs(radius - 34.0 * intake_r));
	float kick_r = 6.2 + 29.0 * (1.0 - pressure.y);
	float kick = pressure.y * (1.0 - smoothstep(0.0, 5.8, abs(radius - kick_r)));
	vec3 circuit = mix(vec3(1.0, 0.38, 0.075), vec3(0.18, 1.0, 0.74), pressure.w);
	vec3 charge_col = vec3(0.24, 0.88, 1.0) * energy * pressure.x * (1.0 - pressure.w);
	EMISSION = circuit * (bar + key * 0.65) * (0.16 + energy * (kick * 3.2 + pressure.w));
	EMISSION += charge_col * ((bar * 1.15 + seam * 0.42) * intake * 1.10 + intake_ring * 0.56 * (0.35 + bevel * 1.5));
	EMISSION += vec3(0.16, 0.22, 0.28) * plate;
	if (pressure.y > 0.0) {
		float lag = kick_r - radius;
		float shock = abs(lag + (tone - 0.5) * 1.5);
		float core_ring = 1.0 - smoothstep(0.0, 0.95, shock);
		float bloom = 1.0 - smoothstep(0.0, 2.6, shock);
		float strength = smoothstep(0.0, 0.22, pressure.y);
		EMISSION += vec3(1.0, 0.45, 0.09) * energy * strength * bloom * (0.88 + 3.4 * max(seam, bevel * 0.7));
		EMISSION += vec3(2.8, 2.2, 1.15) * energy * strength * core_ring * (0.55 + 1.8 * seam);
		float dust = smoothstep(0.0, 2.2, lag) * (1.0 - smoothstep(2.2, 11.5, lag));
		EMISSION += vec3(0.72, 0.34, 0.14) * energy * dust * (0.45 + 0.85 * grain * tone) * pressure.y;
		// Radial ground-bounce fill near the slamming cutters.
		float slam_fill = (1.0 - smoothstep(5.5, 19.0, radius)) * smoothstep(0.45, 1.0, pressure.y);
		EMISSION += vec3(1.0, 0.48, 0.12) * energy * slam_fill * (0.28 + 0.65 * bevel);
	}
	if (pressure.z > 0.0) {
		float fault = abs(sin(9.0 * angle + 0.34 * radius + tone * 2.0 + grain * 0.45)) * radius / 9.0;
		float crack = 1.0 - smoothstep(0.04, 0.16 + aa, fault);
		float spread = 1.0 - smoothstep(pressure.z * 42.0 - 3.0, pressure.z * 42.0 + 2.0, radius);
		EMISSION += vec3(1.0, 0.12, 0.016) * energy * spread * max(crack * 3.8, seam * 1.6);
	}
}
