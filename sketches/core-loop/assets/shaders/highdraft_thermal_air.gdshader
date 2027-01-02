shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform sampler2D wind_ribbon_map : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 ivory_tint : source_color = vec3(1.0, 0.985, 0.93);
uniform vec3 sky_tint : source_color = vec3(0.74, 0.90, 0.98);
uniform float swirl_speed = 0.44;
uniform float column_height = 40.0;
// Tiring air (src/world/rising_air.gd): thinner, and this many seconds behind.
instance uniform float shown = 1.0;
instance uniform float lag_s = 0.0;

varying vec3 local_pos;
varying float rise_t;

void vertex() {
	float now = TIME - lag_s;
	float h = clamp(VERTEX.y / max(column_height, 0.01), 0.0, 1.0);
	// Gentle breathing helical flare so the vortex widens gracefully aloft without clipping bounds.
	float flare = mix(0.68, 1.04, pow(h, 0.72));
	float sway = sin(h * 6.283185 - now * 1.65) * 0.28 * h;
	vec3 v = VERTEX;
	v.x = v.x * flare + sway;
	v.z = v.z * flare + cos(h * 5.0 - now * 1.4) * 0.22 * h;
	VERTEX = v;
	local_pos = v;
	rise_t = h;
}

void fragment() {
	float now = TIME - lag_s;
	float ang = atan(local_pos.z, local_pos.x) / 6.2831853 + 0.5;
	float h = clamp(rise_t, 0.0, 1.0);

	// Three counter-phased sweeping calligraphic helical wind-ribbon streams matching NB3's painterly updraft plumes.
	float helix1 = fract(ang * 2.0 - h * 2.55 + now * swirl_speed);
	float band1 = smoothstep(0.12, 0.34, helix1) * (1.0 - smoothstep(0.46, 0.72, helix1));
	float brush1 = texture(wind_ribbon_map, vec2(ang * 2.0 - h * 1.6 + now * 0.22, h * 2.4 - now * 0.55)).r;
	float rib1 = band1 * smoothstep(0.08, 0.62, brush1);

	float helix2 = fract(ang * 3.0 - h * 3.85 + now * (swirl_speed * 1.38) + 0.37);
	float band2 = smoothstep(0.18, 0.38, helix2) * (1.0 - smoothstep(0.48, 0.68, helix2));
	float brush2 = texture(wind_ribbon_map, vec2(ang * 3.0 - h * 2.2 + now * 0.30 + 0.5, h * 3.1 - now * 0.72)).r;
	float rib2 = band2 * smoothstep(0.14, 0.68, brush2) * 0.82;

	float helix3 = fract(ang * 1.0 - h * 1.35 + now * (swirl_speed * 0.65) + 0.15);
	float band3 = smoothstep(0.05, 0.36, helix3) * (1.0 - smoothstep(0.54, 0.88, helix3));
	float veil = band3 * 0.22;

	// Swirling base mist collar lifting off the steel vent + grazing Fresnel curl silhouette.
	float base_mist = smoothstep(0.0, 0.04, h) * (1.0 - smoothstep(0.08, 0.26, h)) * (0.34 + 0.30 * brush1);
	float fresnel = mix(0.42, 1.0, pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.15));
	float v_fade = smoothstep(0.0, 0.035, h) * (1.0 - smoothstep(0.76, 1.0, h));

	float stroke = clamp((rib1 * 0.92 + rib2 * 0.75 + veil + base_mist) * fresnel, 0.0, 1.0);
	vec3 col = mix(sky_tint, ivory_tint, clamp(0.52 + rib1 * 0.45 + base_mist * 0.35, 0.0, 1.0));
	ALBEDO = col * mix(0.95, 1.18, clamp(rib1 + rib2 * 0.5, 0.0, 1.0));
	ALPHA = clamp(stroke * 0.78 * v_fade * shown, 0.0, 0.80);
}
