shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Raw undyed hemp warp threads hanging from the Loom curtain crossbar.
// Pure visual shader: reads ball position/velocity and camera sightline uniforms
// so threads part before the ball, swing back within ~1 s, and clear the lens
// with zero collision or effect on ball velocity.

uniform float u_time = 0.0;
uniform float u_fall = 0.0;
uniform float u_bar_y_left = 0.0;
uniform float u_bar_y_right = 0.0;
uniform float u_bar_half_span = 4.65;
uniform vec3 u_ball_local = vec3(0.0, -100.0, -100.0);
uniform vec3 u_ball_vel_local = vec3(0.0, 0.0, 10.0);
uniform float u_ball_radius = 1.05;
uniform vec3 u_cam_local = vec3(0.0, 4.0, -12.0);
// Crossing wake pulses: (local_x, age_s, dir_z, speed_norm). age_s < 0 means inactive.
uniform vec4 u_pulse0 = vec4(0.0, -1.0, 1.0, 0.0);
uniform vec4 u_pulse1 = vec4(0.0, -1.0, 1.0, 0.0);
// Base mattes: raw undyed flax/hemp, darker than cream (cream = player-usable).
uniform vec3 u_hemp_tint : source_color = vec3(0.41, 0.35, 0.27);

varying float v_hang;
varying float v_fiber;

float wake_push(float x, vec4 pulse, out float wake_z) {
	wake_z = 0.0;
	if (pulse.y < 0.0 || pulse.y > 1.6) {
		return 0.0;
	}
	float dx = x - pulse.x;
	float lat = exp(-(dx * dx) / 7.2);
	float env = exp(-3.6 * pulse.y);
	float osc = cos(6.6 * pulse.y);
	float amp = (1.15 + 0.65 * clamp(pulse.w, 0.0, 1.0)) * lat * env;
	float side = tanh(dx * 2.1);
	if (abs(dx) < 0.02) {
		side = 0.65;
	}
	wake_z = pulse.z * amp * osc * 1.1;
	return side * amp * (0.45 + 0.55 * osc);
}

void vertex() {
	// Smooth vertical envelope: top stays pinned at crossbar, full lower strand bows gracefully
	// without an elbow kink at ball height.
	float frac = clamp(-VERTEX.y, 0.0, 1.0);
	float hang = sin(frac * 1.5707963);
	hang = hang * hang * 0.35 + frac * frac * 0.65;
	float sx = INSTANCE_CUSTOM.x;
	float slen = max(INSTANCE_CUSTOM.y, 1.0);
	float phase = INSTANCE_CUSTOM.z;

	// Bar offset at this strand's X (lets one broken end drop while the other stays lashed up).
	float u_span = clamp((sx + u_bar_half_span) / max(2.0 * u_bar_half_span, 0.01), 0.0, 1.0);
	float bar_off_y = mix(u_bar_y_left, u_bar_y_right, u_span);

	vec3 p = vec3(VERTEX.x, bar_off_y + VERTEX.y * slen, VERTEX.z);
	// Strand anchor in curtain local space (for camera clearance, use midpoint height so no kink).
	vec3 w_mid = vec3(sx, bar_off_y - slen * 0.55, 0.0);

	// Subtle idle breeze (small so the opening reads clearly from 60 m).
	float wind_x = (sin(u_time * 1.35 + phase) * 0.045 + sin(u_time * 2.7 + phase * 1.7) * 0.02) * hang;
	float wind_z = (sin(u_time * 1.05 + phase * 0.8) * 0.08 + 0.03) * hang;

	// Live radial parting around the ball (evaluated per-strand, not per-vertex, to avoid kinks).
	vec3 fwd_ball = u_ball_local + normalize(u_ball_vel_local + vec3(0.0, 0.0, 0.001)) * 0.9;
	float dz_now = min(abs(u_ball_local.z), abs(fwd_ball.z));
	float dx_now = sx - u_ball_local.x;
	// Only fade if the ball sails well above the crossbar; below the bar, the strand bows aside.
	float in_y = 1.0 - smoothstep(0.6, 2.8, u_ball_local.y);
	float in_z = 1.0 - smoothstep(0.8, 3.6, dz_now);
	float in_x = exp(-(dx_now * dx_now) / 4.8);
	float part_live = in_x * in_z * in_y;
	float side_sign = tanh(dx_now * 2.4);
	if (abs(dx_now) < 0.015) {
		side_sign = (phase > 3.14159) ? 1.0 : -1.0;
	}
	float push_x = side_sign * part_live * (u_ball_radius + 1.35);
	float dir_z = (u_ball_vel_local.z >= 0.0) ? 1.0 : -1.0;
	float push_z = dir_z * part_live * 1.2;

	// Damped swing-back after crossing (~1 s settle).
	float wz0 = 0.0;
	float wz1 = 0.0;
	push_x += wake_push(sx, u_pulse0, wz0) + wake_push(sx, u_pulse1, wz1);
	push_z += wz0 + wz1;

	// Camera lens & sightline clearance (evaluated per-strand so it parts cleanly with no kink).
	vec3 seg = u_ball_local - u_cam_local;
	float seg_len2 = max(dot(seg, seg), 0.001);
	vec3 rel = w_mid - u_cam_local;
	float t_seg = clamp(dot(rel, seg) / seg_len2, 0.0, 1.0);
	vec3 nearest = u_cam_local + seg * t_seg;
	float d_line = abs(w_mid.x - nearest.x);
	float d_cam = length(vec2(sx - u_cam_local.x, u_cam_local.z));
	float near_cam = (1.0 - smoothstep(0.6, 2.4, d_cam));
	float near_line = (1.0 - smoothstep(0.45, 1.65, d_line)) * step(0.05, t_seg) * step(t_seg, 0.98) * (1.0 - smoothstep(0.8, 2.8, abs(nearest.z)));
	float clear_amt = max(near_cam, near_line);
	float clear_dir = (sx >= nearest.x) ? 1.0 : -1.0;
	push_x += clear_dir * clear_amt * 1.65;

	// Apply sway & parting weighted smoothly by hang so the top stays tied to the bar.
	p.x += (wind_x + push_x) * hang;
	p.z += (wind_z + push_z) * hang;

	// Slight lift when pushed sideways so the strand acts like a hanging cord of constant length.
	float lateral = length(vec2((wind_x + push_x) * hang, (wind_z + push_z) * hang));
	p.y += min(lateral * lateral * 0.14 / slen, slen * 0.30) * frac;

	// Clamp bottom onto the deck/road surface when the bar drops (keep visible above road top).
	float deck_y = -(6.0 - 0.34 * 0.45) + 0.09 + 0.025 * sin(phase);
	if (p.y < deck_y) {
		float over = deck_y - p.y;
		float lay_dir = (mod(phase, 2.0) < 1.0) ? 1.0 : -1.0;
		p.y = deck_y;
		p.z += over * 0.88 * lay_dir;
		p.x += sin(phase * 3.0 + frac * 4.0) * min(over * 0.08, 0.25);
	}

	VERTEX = p;
	v_hang = frac;
	v_fiber = sx * 7.3 + phase;
}

void fragment() {
	// Subtle vertical twist/ply variation so threads read as coarse raw hemp up close.
	float ply = 0.88 + 0.12 * sin(v_hang * 72.0 + v_fiber * 3.0);
	float wear = mix(1.04, 0.78, smoothstep(0.55, 1.0, v_hang));
	vec3 base = mix(u_hemp_tint, COLOR.rgb, 0.55);
	ALBEDO = base * ply * wear;
	ROUGHNESS = 0.95;
	METALLIC = 0.0;
	SPECULAR = 0.06;
}
