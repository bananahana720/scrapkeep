shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D wind_ribbon_map : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float fx_time = 0.0;
uniform float column_height = 40.0;
uniform float column_radius = 5.0;
uniform float occupied = 0.0;
uniform vec4 lift_tint : source_color;
uniform vec4 edge_tint : source_color;
uniform float idle_opacity = 0.72;
uniform float occupied_opacity = 0.92;

varying float fade;
varying float rise_t;
varying vec2 ribbon_uv;

void vertex() {
	// Occupancy changes density, swirl energy, and opacity without teleporting rise phases.
	vec3 local_v = VERTEX;
	float speed = 3.2 * mix(0.8, 1.2, INSTANCE_CUSTOM.w);
	float y = mod(INSTANCE_CUSTOM.x * column_height + fx_time * speed, column_height);
	float rise = y / max(column_height, 0.001);
	float swirl = mix(0.18, 0.36, occupied);
	float angle = INSTANCE_CUSTOM.y * 6.283185 + fx_time * swirl + rise * mix(1.65, 2.35, occupied);
	float radius = INSTANCE_CUSTOM.z * column_radius * mix(0.28, 1.05, rise) + sin(rise * 6.283185 + fx_time * 1.4 + INSTANCE_CUSTOM.w * 6.283) * 0.35;

	// Gently orient and elongate calligraphic wind ribbons along helical airflow.
	float c = cos(angle);
	float s = sin(angle);
	vec3 spun = vec3(
		(local_v.x * c - local_v.z * s) * mix(1.32, 1.48, occupied),
		local_v.y * mix(1.48, 1.72, occupied),
		(local_v.x * s + local_v.z * c) * mix(1.32, 1.48, occupied)
	);
	VERTEX = spun + vec3(c * radius, y, s * radius);

	fade = smoothstep(0.0, 0.07, rise) * (1.0 - smoothstep(0.84, 1.0, rise));
	rise_t = rise;
	ribbon_uv = vec2(
		(local_v.x + local_v.z) * 0.42 + INSTANCE_CUSTOM.y * 2.0 + INSTANCE_CUSTOM.w * 0.7,
		rise * 2.2 - fx_time * 0.42 + INSTANCE_CUSTOM.x * 1.3
	);
}

void fragment() {
	float brush = texture(wind_ribbon_map, ribbon_uv).r;
	float stroke = mix(0.58, 1.0, smoothstep(0.06, 0.68, brush));
	vec3 ivory = vec3(1.24, 1.22, 1.14);
	vec3 sky_wisp = mix(edge_tint.rgb, vec3(0.86, 0.95, 1.0), 0.62);
	vec3 ribbon_col = mix(sky_wisp, ivory, 0.64 + 0.26 * smoothstep(0.18, 0.78, rise_t));
	vec3 active_col = mix(ribbon_col, mix(lift_tint.rgb * 1.28, ivory, 0.35), occupied * 0.48);
	ALBEDO = mix(active_col, ivory * 1.12, smoothstep(0.45, 0.90, brush) * (0.42 + 0.25 * occupied));
	ALPHA = fade * clamp(stroke * 1.18, 0.0, 1.0) * mix(idle_opacity, occupied_opacity, occupied);
}
