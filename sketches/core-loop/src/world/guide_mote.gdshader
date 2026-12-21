shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

#include "res://assets/shaders/chase_clearance.gdshaderinc"

// Soft directional mote emitted along a launcher's real RideRail arc.
// Fades in with proximity and fades completely away before reaching the camera lens
// (plus shared chase_clearance cone around the pod) so nothing crosses the screen hard-edged.
uniform vec4 tint : source_color = vec4(0.94, 0.88, 0.76, 1.0);
uniform vec4 accent : source_color = vec4(0.90, 0.93, 0.92, 1.0);
uniform float alpha = 0.68;
uniform float near_fade_start = 16.0;
uniform float near_fade_end = 9.0;
uniform float far_fade_start = 122.0;
uniform float far_fade_end = 85.0;
uniform float view_fade = 1.0;
uniform float feather = 0.82;
uniform float ember_accent = 0.0;

varying float v_cam_dist;
varying float v_accent_mix;
varying float v_life;
varying vec3 v_eye;

float wisp_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float wisp_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(wisp_hash(i), wisp_hash(i + vec2(1.0, 0.0)), u.x),
		mix(wisp_hash(i + vec2(0.0, 1.0)), wisp_hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	v_accent_mix = COLOR.r;
	v_life = COLOR.g;
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_cam_dist = length(world_pos - INV_VIEW_MATRIX[3].xyz);
	v_eye = (VIEW_MATRIX * vec4(world_pos, 1.0)).xyz;
}

void fragment() {
	float u = (UV.x - 0.5) * 2.0;
	float v = UV.y;
	// Soft billowing wisp (dust/steam/cloud shred) — zero flat leading edge, zero sharp dart tip.
	float noise_lo = wisp_noise(vec2(u * 1.8 + v_life * 7.3, v * 3.4 - v_life * 5.0));
	float noise_hi = wisp_noise(vec2(u * 3.6 - v_life * 4.1, v * 6.8 + v_life * 3.2));
	float puff = mix(noise_lo, noise_hi, 0.35);

	// Rounded drifting streak: fuller soft head, frayed dispersing tail.
	float env_v = sin(clamp(v, 0.0, 1.0) * 3.14159265);
	float is_ember = ember_accent * step(0.5, v_accent_mix);
	float half_w_wisp = mix(0.88, 0.36, smoothstep(0.10, 0.92, v)) * pow(env_v, 0.58) * mix(0.75, 1.15, puff);
	float across_wisp = 1.0 - smoothstep(half_w_wisp * max(0.08, 1.0 - feather), max(half_w_wisp, 0.05), abs(u));
	float along_wisp = smoothstep(0.0, 0.30, v) * pow(1.0 - v, 1.25) * mix(0.42, 1.18, puff);

	// Tiny soft glowing ember spark for World 2 accents (round dot, never a triangle).
	vec2 ec = vec2(u * 2.2, (v - 0.28) * 3.6);
	float ember_shape = exp(-dot(ec, ec) * 2.4);

	float shape = mix(across_wisp * along_wisp, ember_shape, is_ember);
	// Guaranteed clear lens: fade out completely before 9 m from camera + shared chase cone.
	float near_keep = smoothstep(near_fade_end, near_fade_start, v_cam_dist);
	float cone_keep = chase_coverage(v_eye, VIEW_MATRIX);
	// Fade in once within ~100 m; distant arcs whisper rather than clutter.
	float far_keep = 1.0 - smoothstep(far_fade_end, far_fade_start, v_cam_dist);
	// Fade softly at mouth and landing end of the arc.
	float end_keep = smoothstep(0.0, 0.08, v_life) * smoothstep(1.0, 0.86, v_life);
	vec3 col = mix(tint.rgb, accent.rgb, v_accent_mix);
	// Slightly brighter soft head fading toward tail for greyscale motion readability.
	col *= mix(1.16, 0.76, v);
	float final_a = clamp(shape * mix(alpha, 0.92, is_ember) * near_keep * cone_keep * far_keep * end_keep * view_fade, 0.0, 0.86);
	ALBEDO = col * mix(1.0, 1.35, is_ember);
	ALPHA = final_a;
}
