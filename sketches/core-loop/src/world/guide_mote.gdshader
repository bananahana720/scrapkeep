shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

// Soft directional mote emitted along a launcher's real RideRail arc.
// Fades in with proximity and fades completely away before reaching the camera lens
// so nothing can ever cross the screen as a hard-edged shape.
uniform vec4 tint : source_color = vec4(0.94, 0.88, 0.76, 1.0);
uniform vec4 accent : source_color = vec4(0.90, 0.93, 0.92, 1.0);
uniform float alpha = 0.78;
uniform float near_fade_start = 16.0;
uniform float near_fade_end = 9.0;
uniform float far_fade_start = 125.0;
uniform float far_fade_end = 85.0;
uniform float view_fade = 1.0;
uniform float feather = 0.42;

varying float v_cam_dist;
varying float v_accent_mix;
varying float v_life;

void vertex() {
	v_accent_mix = COLOR.r;
	v_life = COLOR.g;
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_cam_dist = length(world_pos - INV_VIEW_MATRIX[3].xyz);
}

void fragment() {
	// Elongated teardrop streak along local UV (U across, V head->tail).
	float u = (UV.x - 0.5) * 2.0;
	float v = UV.y;
	// Taper sharply toward the tail and round smoothly at the leading head.
	float half_w = mix(0.92, 0.14, pow(v, 0.75));
	float across = 1.0 - smoothstep(half_w * (1.0 - feather), half_w, abs(u));
	float along = smoothstep(0.0, 0.18, v) * pow(1.0 - v, 1.15);
	float shape = across * along;
	// Guaranteed clear lens: fade out completely before 9 m from camera.
	float near_keep = smoothstep(near_fade_end, near_fade_start, v_cam_dist);
	// Fade out smoothly beyond ~125 m so distant arcs whisper rather than clutter.
	float far_keep = 1.0 - smoothstep(far_fade_end, far_fade_start, v_cam_dist);
	// Fade softly at mouth and landing end of the arc.
	float end_keep = smoothstep(0.0, 0.10, v_life) * smoothstep(1.0, 0.86, v_life);
	vec3 col = mix(tint.rgb, accent.rgb, v_accent_mix);
	// Brighter leading tip for greyscale motion readability.
	col *= mix(1.18, 0.72, v);
	ALBEDO = col;
	ALPHA = clamp(shape * alpha * near_keep * far_keep * end_keep * view_fade, 0.0, 0.90);
}
