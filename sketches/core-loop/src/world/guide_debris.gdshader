shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_prepass_alpha;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// GPU-posed world-lit solid wind-carried debris along a launcher's real RideRail parabola:
// p(t) = arc_origin + arc_velocity * t + 0.5 * (0, -arc_gravity, 0) * t^2
// Zero per-instance GDScript updates per frame: only `arc_time` changes!
// INSTANCE_CUSTOM: x = offset [0..1], y = seed [0..1], z = is_spark (0/1), w = 1.0
uniform vec3 arc_origin = vec3(0.0);
uniform vec3 arc_velocity = vec3(0.0, 20.0, 0.0);
uniform float arc_gravity = 26.0;
uniform float arc_flight_t = 2.0;
uniform float arc_rate = 0.4;
uniform float arc_phase = 0.0;
uniform float arc_time = 0.0;
uniform vec3 debris_size = vec3(0.8, 0.8, 2.0);
uniform float flutter_amp = 0.0;
uniform float near_fade_start = 16.0;
uniform float near_fade_end = 9.0;
uniform float far_fade_start = 190.0;
uniform float far_fade_end = 136.0;
uniform float view_fade = 1.0;
uniform float spark_emit = 2.8;

varying vec3 v_col;
varying float v_is_spark;
varying float v_u;
varying float v_cam_dist;
varying vec3 v_eye;

float weighted_u(float x) {
	float w = fract(x);
	return clamp(w - sin(w * 6.2831853 * 2.0) * 0.048, 0.0, 1.0);
}

mat3 rot_axis(vec3 axis, float a) {
	float s = sin(a);
	float c = cos(a);
	float oc = 1.0 - c;
	return mat3(
		vec3(oc * axis.x * axis.x + c, oc * axis.x * axis.y + axis.z * s, oc * axis.z * axis.x - axis.y * s),
		vec3(oc * axis.x * axis.y - axis.z * s, oc * axis.y * axis.y + c, oc * axis.y * axis.z + axis.x * s),
		vec3(oc * axis.z * axis.x + axis.y * s, oc * axis.y * axis.z - axis.x * s, oc * axis.z * axis.z + c)
	);
}

void vertex() {
	float offset = INSTANCE_CUSTOM.x;
	float seed = INSTANCE_CUSTOM.y;
	v_is_spark = INSTANCE_CUSTOM.z;
	v_col = COLOR.rgb;

	float u = weighted_u(offset + arc_time * arc_rate * (0.86 + seed * 0.28) + arc_phase);
	v_u = u;
	float t = u * arc_flight_t;
	vec3 p = arc_origin + arc_velocity * t + vec3(0.0, -0.5 * arc_gravity * t * t, 0.0);
	vec3 vel = arc_velocity + vec3(0.0, -arc_gravity * t, 0.0);
	float spd = max(length(vel), 0.001);
	vec3 fwd = vel / spd;
	vec3 up_ref = abs(fwd.y) < 0.96 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 right_v = normalize(cross(fwd, up_ref));
	vec3 up_v = normalize(cross(right_v, fwd));
	// Local -Z faces fwd to match Basis.looking_at(fwd, up).
	mat3 basis = mat3(right_v, up_v, -fwd);

	float fallout = smoothstep(0.80, 1.0, u);
	float spread = mix(0.85, 2.2, fallout);
	float side = sin(seed * 41.7 + u * 8.4 + arc_time * 1.4) * 1.15 * spread;
	float vert = cos(seed * 29.3 + u * 6.1) * 0.72 - fallout * fallout * 3.8;
	vec3 center = p + right_v * side + vec3(0.0, vert, 0.0);

	float s_mult = v_is_spark > 0.5 ? (0.48 + seed * 0.28) : (0.78 + seed * 0.56);
	vec3 local_v = VERTEX * (debris_size * s_mult);
	vec3 local_n = NORMAL;

	if (flutter_amp > 0.001 && v_is_spark < 0.5) {
		float tail = clamp(VERTEX.z + 0.5, 0.0, 1.0);
		float wave = sin(arc_time * 9.5 + seed * 23.0 + VERTEX.z * 5.2);
		local_v.x += wave * flutter_amp * tail * tail;
		local_v.y += cos(arc_time * 7.2 + seed * 17.0 + VERTEX.z * 4.0) * flutter_amp * 0.55 * tail;
	}

	if (v_is_spark < 0.5) {
		mat3 spin = rot_axis(fwd, arc_time * (2.4 + seed * 3.2) + seed * 6.2831853);
		vec3 rx = normalize(spin * right_v);
		spin = rot_axis(rx, sin(arc_time * (1.8 + seed * 2.1) + seed * 11.0) * 0.65) * spin;
		vec3 world_pos = center + spin * (basis * local_v);
		vec3 world_n = normalize(spin * (basis * local_n));
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world_pos, 1.0)).xyz;
		NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(world_n, 0.0)).xyz);
	} else {
		vec3 world_pos = center + local_v;
		VERTEX = (inverse(MODEL_MATRIX) * vec4(world_pos, 1.0)).xyz;
	}

	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_cam_dist = length(wp - INV_VIEW_MATRIX[3].xyz);
	v_eye = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
}

void fragment() {
	float near_keep = smoothstep(near_fade_end, near_fade_start, v_cam_dist);
	float cone_keep = chase_coverage(v_eye, VIEW_MATRIX);
	float far_keep = 1.0 - smoothstep(far_fade_end, far_fade_start, v_cam_dist);
	float end_keep = smoothstep(0.0, 0.04, v_u) * smoothstep(1.0, 0.90, v_u);
	vec3 lin_col = pow(max(v_col, vec3(0.0)), vec3(2.2));
	ALBEDO = lin_col;
	ROUGHNESS = mix(0.76, 0.22, v_is_spark);
	METALLIC = mix(0.18, 0.0, v_is_spark);
	EMISSION = lin_col * (v_is_spark * spark_emit);
	ALPHA = clamp(near_keep * cone_keep * far_keep * end_keep * view_fade, 0.0, 1.0);
}
