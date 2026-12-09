shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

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
	// Strictly 2 draws/thermal (Motes + Streaks); curl and stretch each instance into sweeping helical wind streamers.
	vec3 local_v = VERTEX;
	float speed = 4.0 * mix(0.82, 1.24, INSTANCE_CUSTOM.w);
	float y = mod(INSTANCE_CUSTOM.x * column_height + fx_time * speed, column_height);
	float rise = y / max(column_height, 0.001);
	float swirl = mix(0.45, 0.95, occupied);
	float twist = rise * mix(3.4, 4.8, occupied);
	float angle = INSTANCE_CUSTOM.y * 6.283185 + fx_time * swirl + twist;
	float base_r = mix(0.42, 1.18, pow(rise, 0.75)) * column_radius;
	float radius = mix(0.45, 1.05, INSTANCE_CUSTOM.z) * base_r + sin(rise * 6.283185 + fx_time * 1.8 + INSTANCE_CUSTOM.w * 6.283) * 0.42;

	// Elongate and lean each streamer along the tangent of the rising spiral vortex.
	float c = cos(angle);
	float s = sin(angle);
	float stretch_y = mix(2.35, 3.05, occupied) * mix(0.85, 1.25, INSTANCE_CUSTOM.w);
	float stretch_w = mix(1.45, 1.80, occupied);
	float arc_bend = local_v.y * 0.48;
	float a_loc = angle + arc_bend;
	float ca = cos(a_loc);
	float sa = sin(a_loc);
	vec3 spun = vec3(
		(local_v.x * ca - local_v.z * sa) * stretch_w,
		local_v.y * stretch_y,
		(local_v.x * sa + local_v.z * ca) * stretch_w
	);
	VERTEX = spun + vec3(c * radius, y, s * radius);

	fade = smoothstep(0.0, 0.06, rise) * (1.0 - smoothstep(0.80, 1.0, rise));
	rise_t = rise;
	ribbon_uv = vec2(
		(local_v.x + local_v.z) * 0.55 + INSTANCE_CUSTOM.y * 2.0 + INSTANCE_CUSTOM.w * 0.7,
		rise * 2.6 - fx_time * 0.52 + INSTANCE_CUSTOM.x * 1.3 + local_v.y * 0.35
	);
}

void fragment() {
	float brush = texture(wind_ribbon_map, ribbon_uv).r;
	float stroke = mix(0.62, 1.0, smoothstep(0.05, 0.62, brush));
	vec3 ivory = vec3(1.26, 1.24, 1.16);
	vec3 sky_wisp = mix(edge_tint.rgb, vec3(0.82, 0.94, 1.0), 0.68);
	vec3 ribbon_col = mix(sky_wisp, ivory, 0.68 + 0.24 * smoothstep(0.12, 0.74, rise_t));
	vec3 active_col = mix(ribbon_col, mix(lift_tint.rgb * 1.32, ivory, 0.38), occupied * 0.52);
	ALBEDO = mix(active_col, ivory * 1.14, smoothstep(0.40, 0.88, brush) * (0.48 + 0.28 * occupied));
	ALPHA = fade * clamp(stroke * 1.16, 0.0, 1.0) * clamp(mix(idle_opacity, occupied_opacity, occupied) * 1.15, 0.0, 0.94);
}
