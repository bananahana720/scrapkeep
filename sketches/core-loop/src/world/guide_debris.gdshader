shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_prepass_alpha;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// World-lit solid wind-carried debris along a launcher's real RideRail arc:
// - World 1 (spillway): dry leaves, straw and rust flakes
// - World 2 (dig): dark basalt stone chips + frequent glowing amber sparks
// - World 3 (highdraft): torn red and ochre pennant cloth strips that flutter
// COLOR.rgb carries the piece's albedo; INSTANCE_CUSTOM.x is seed [0..1],
// INSTANCE_CUSTOM.y is spark flag (0=solid lit debris, 1=emissive ember spark),
// INSTANCE_CUSTOM.z is arc progress u [0..1] for mouth/apex fade.
uniform float flutter_amp = 0.0;
uniform float flutter_time = 0.0;
uniform float near_fade_start = 16.0;
uniform float near_fade_end = 9.0;
uniform float far_fade_start = 148.0;
uniform float far_fade_end = 104.0;
uniform float view_fade = 1.0;
uniform float spark_emit = 2.8;

varying vec3 v_col;
varying float v_is_spark;
varying float v_u;
varying float v_cam_dist;
varying vec3 v_eye;

void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	v_is_spark = INSTANCE_CUSTOM.y;
	v_u = INSTANCE_CUSTOM.z;
	v_col = COLOR.rgb;
	// Subtle pennant cloth flutter along local X/Y driven by V position (-Z head -> +Z tail).
	if (flutter_amp > 0.001 && v_is_spark < 0.5) {
		float tail = clamp((VERTEX.z + 0.5), 0.0, 1.0);
		float wave = sin(flutter_time * 9.5 + seed * 23.0 + VERTEX.z * 5.2);
		VERTEX.x += wave * flutter_amp * tail * tail;
		VERTEX.y += cos(flutter_time * 7.2 + seed * 17.0 + VERTEX.z * 4.0) * flutter_amp * 0.55 * tail;
	}
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_cam_dist = length(world_pos - INV_VIEW_MATRIX[3].xyz);
	v_eye = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz;
}

void fragment() {
	float near_keep = smoothstep(near_fade_end, near_fade_start, v_cam_dist);
	float cone_keep = chase_coverage(v_eye, VIEW_MATRIX);
	float far_keep = 1.0 - smoothstep(far_fade_end, far_fade_start, v_cam_dist);
	float end_keep = smoothstep(0.0, 0.04, v_u) * smoothstep(1.0, 0.90, v_u);
	// Instance colors from MultiMesh arrive in sRGB; convert to linear for accurate dark contrast.
	vec3 lin_col = pow(max(v_col, vec3(0.0)), vec3(2.2));
	ALBEDO = lin_col;
	ROUGHNESS = mix(0.76, 0.22, v_is_spark);
	METALLIC = mix(0.18, 0.0, v_is_spark);
	EMISSION = lin_col * (v_is_spark * spark_emit);
	ALPHA = clamp(near_keep * cone_keep * far_keep * end_keep * view_fade, 0.0, 1.0);
}
