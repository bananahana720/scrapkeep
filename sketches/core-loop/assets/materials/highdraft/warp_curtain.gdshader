shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Raw undyed hemp warp threads hanging from the Loom curtain crossbar.
// Pure visual shader: reads ball position/velocity and camera sightline uniforms
// so threads part before the ball, swing back within ~1 s, and clear the lens
// with zero collision or effect on ball velocity.

uniform float u_time = 0.0;
uniform float u_fall = 0.0;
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
	// Unit strand runs y = 0 (pinned at crossbar) down to y = -1 (free tip).
	float frac = clamp(-VERTEX.y, 0.0, 1.0);
	float hang = pow(frac, 1.28);
	float sx = INSTANCE_CUSTOM.x;
	float slen = max(INSTANCE_CUSTOM.y, 1.0);
	float phase = INSTANCE_CUSTOM.z;

	vec3 p = vec3(VERTEX.x, VERTEX.y * slen, VERTEX.z);
	// Strand center in curtain local space (bar sits at y = 0).
	vec3 w = vec3(sx, p.y, 0.0);

	// Subtle idle breeze (small so the opening reads clearly from 60 m).
	float wind_x = (sin(u_time * 1.35 + phase) * 0.045 + sin(u_time * 2.7 + phase * 1.7) * 0.02) * hang;
	float wind_z = (sin(u_time * 1.05 + phase * 0.8) * 0.08 + 0.03) * hang;

	// Live radial parting around the ball (anticipates slightly ahead in ball velocity).
	vec3 fwd_ball = u_ball_local + normalize(u_ball_vel_local + vec3(0.0, 0.0, 0.001)) * 0.9;
	float dz_now = min(abs(u_ball_local.z), abs(fwd_ball.z));
	float dx_now = sx - u_ball_local.x;
	float dy_now = w.y - u_ball_local.y;
	float reach = u_ball_radius + 1.95;
	float in_y = 1.0 - smoothstep(reach * 0.4, reach * 1.4, abs(dy_now));
	float in_z = 1.0 - smoothstep(0.6, 3.2, dz_now);
	float in_x = exp(-(dx_now * dx_now) / 4.2);
	float part_live = in_x * in_z * in_y;
	float side_sign = tanh(dx_now * 2.6);
	if (abs(dx_now) < 0.015) {
		side_sign = (phase > 3.14159) ? 1.0 : -1.0;
	}
	float push_x = side_sign * part_live * (u_ball_radius + 1.15);
	float dir_z = (u_ball_vel_local.z >= 0.0) ? 1.0 : -1.0;
	float push_z = dir_z * part_live * 1.25;

	// Damped swing-back after crossing (~1 s settle).
	float wz0 = 0.0;
	float wz1 = 0.0;
	push_x += wake_push(sx, u_pulse0, wz0) + wake_push(sx, u_pulse1, wz1);
	push_z += wz0 + wz1;

	// Camera lens & sightline clearance so no thread hangs across the picture.
	vec3 seg = u_ball_local - u_cam_local;
	float seg_len2 = max(dot(seg, seg), 0.001);
	vec3 rel = w - u_cam_local;
	float t_seg = clamp(dot(rel, seg) / seg_len2, 0.0, 1.0);
	vec3 nearest = u_cam_local + seg * t_seg;
	float d_line = length(vec2(w.x - nearest.x, w.y - nearest.y));
	float d_cam = length(w - u_cam_local);
	float near_cam = (1.0 - smoothstep(0.6, 2.1, d_cam)) * step(abs(w.z - nearest.z), 2.5);
	float near_line = (1.0 - smoothstep(0.35, 1.15, d_line)) * step(0.05, t_seg) * step(t_seg, 0.98) * (1.0 - smoothstep(0.5, 2.0, abs(w.z - nearest.z)));
	float clear_amt = max(near_cam, near_line);
	float clear_dir = (sx >= nearest.x) ? 1.0 : -1.0;
	push_x += clear_dir * clear_amt * 1.45;

	// Apply sway & parting weighted by hang so the top stays tied to the bar.
	p.x += (wind_x + push_x) * hang;
	p.z += (wind_z + push_z) * hang;

	// Slight lift when pushed sideways so the strand acts like a hanging cord of constant length.
	float lateral = length(vec2((wind_x + push_x) * hang, (wind_z + push_z) * hang));
	p.y += min(lateral * lateral * 0.14 / slen, slen * 0.35) * frac;

	// When a post breaks and the crossbar falls, drape threads flat along the deck.
	if (u_fall > 0.001) {
		float f = smoothstep(0.0, 1.0, u_fall);
		float lay_dir = (mod(phase, 2.0) < 1.0) ? 1.0 : -1.0;
		p.y = mix(p.y, -0.02 + 0.03 * sin(phase), f);
		p.z = mix(p.z, frac * slen * 0.85 * lay_dir, f);
		p.x += sin(phase * 3.0 + frac * 4.0) * 0.25 * f;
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
