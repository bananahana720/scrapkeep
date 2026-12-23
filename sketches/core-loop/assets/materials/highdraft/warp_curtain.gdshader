shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Pale thin round undyed hemp warp threads hanging from the Loom curtain crossbar.
// Pure visual shader: reads ball position/velocity and camera sightline uniforms
// so a slow ball gently parts the strands, a fast ball throws them up and forward
// swinging for ~2 s, and close bends stay smooth with zero collision or ball impact.

uniform float u_time = 0.0;
uniform float u_fall = 0.0;
uniform float u_fall_side = 0.0;
uniform float u_fall_dir = 1.0;
uniform float u_fall_bar_x = 0.0;
uniform float u_fall_bar_z = 0.0;
uniform vec3 u_ball_local = vec3(0.0, -100.0, -100.0);
uniform vec3 u_ball_vel_local = vec3(0.0, 0.0, 10.0);
uniform float u_ball_radius = 1.05;
uniform vec3 u_cam_local = vec3(0.0, 4.0, -12.0);
// Crossing wake pulses: (local_x, age_s, dir_z, speed_norm). age_s < 0 means inactive.
uniform vec4 u_pulse0 = vec4(0.0, -1.0, 1.0, 0.0);
uniform vec4 u_pulse1 = vec4(0.0, -1.0, 1.0, 0.0);
// Pale raw undyed hemp (lighter than ash posts, darker/greyer than player-usable cream).
uniform vec3 u_hemp_tint : source_color = vec3(0.62, 0.57, 0.47);

varying float v_hang;
varying float v_fiber;

void apply_wake(float x, vec4 pulse, out float wx, out float wz, out float wy) {
	wx = 0.0;
	wz = 0.0;
	wy = 0.0;
	if (pulse.y < 0.0 || pulse.y > 2.5) {
		return;
	}
	float sp = clamp(pulse.w, 0.0, 1.35);
	float dx = x - pulse.x;
	float width_k = mix(4.2, 10.5, clamp(sp, 0.0, 1.0));
	float lat = exp(-(dx * dx) / width_k);
	// Slow balls settle quickly (~0.9 s); fast balls keep swinging for ~2 s (peak clearly visible at 1.0 s).
	float damp = mix(3.4, 1.20, clamp(sp, 0.0, 1.0));
	float freq = mix(5.2, 6.283185, clamp(sp, 0.0, 1.0));
	float env = exp(-damp * pulse.y);
	float osc = cos(freq * pulse.y);
	float side = tanh(dx * 2.0);
	if (abs(dx) < 0.025) {
		side = 0.7;
	}
	float side_amp = mix(1.05, 2.35, clamp(sp, 0.0, 1.0)) * lat * env;
	// Forward whip and upward throw scale strongly with speed so 10/20/30 m/s read clearly.
	float fwd_amp = (0.35 + sp * sp * 3.1) * lat * env;
	float lift_amp = (0.06 + sp * sp * 2.35) * lat * env;
	wx = side * side_amp * (0.45 + 0.55 * osc);
	wz = pulse.z * fwd_amp * osc;
	wy = lift_amp * abs(osc) * (0.65 + 0.35 * max(0.0, osc));
}

void vertex() {
	// Unit tubular strand runs y = 0 (pinned at crossbar) down to y = -1 (free tip).
	float frac = clamp(-VERTEX.y, 0.0, 1.0);
	// C2-smooth vertical bend envelope: zero angular corner near camera or ball.
	float hang = frac * frac * (3.0 - 2.0 * frac) * 0.45 + pow(frac, 1.35) * 0.55;
	float sx = INSTANCE_CUSTOM.x;
	float slen = max(INSTANCE_CUSTOM.y, 1.0);
	float phase = INSTANCE_CUSTOM.z;

	vec3 p = vec3(VERTEX.x, VERTEX.y * slen, VERTEX.z);
	vec3 w_mid = vec3(sx, -slen * 0.55, 0.0);

	// Gentle idle breeze.
	float wind_x = (sin(u_time * 1.25 + phase) * 0.035 + sin(u_time * 2.4 + phase * 1.7) * 0.015) * hang;
	float wind_z = (sin(u_time * 1.0 + phase * 0.8) * 0.065 + 0.025) * hang;

	// Speed-sensitive live push (slow = gentle part, fast = wide throw + forward whip + lift).
	float sp_live = clamp(length(u_ball_vel_local) / 30.0, 0.0, 1.35);
	vec3 vel_dir = normalize(u_ball_vel_local + vec3(0.0, 0.0, 0.001));
	vec3 fwd_ball = u_ball_local + vel_dir * (0.6 + sp_live * 1.1);
	float dz_now = min(abs(u_ball_local.z), abs(fwd_ball.z));
	float dx_now = sx - u_ball_local.x;
	float in_y = 1.0 - smoothstep(0.5, 2.8, u_ball_local.y);
	float in_z = 1.0 - smoothstep(0.7, 3.8 + sp_live * 1.2, dz_now);
	float in_x = exp(-(dx_now * dx_now) / mix(4.2, 8.2, clamp(sp_live, 0.0, 1.0)));
	float part_live = in_x * in_z * in_y;
	float side_sign = tanh(dx_now * 2.2);
	if (abs(dx_now) < 0.02) {
		side_sign = (phase > 3.14159) ? 1.0 : -1.0;
	}
	float dir_z = (u_ball_vel_local.z >= 0.0) ? 1.0 : -1.0;
	float push_x = side_sign * part_live * (u_ball_radius + 0.55 + sp_live * 1.65);
	float push_z = dir_z * part_live * (0.30 + sp_live * sp_live * 2.95);
	float lift_y = part_live * (0.04 + sp_live * sp_live * 2.25);

	// Damped swing-back wake (short settle slow, ~2 s swing fast).
	float wx0 = 0.0; float wz0 = 0.0; float wy0 = 0.0;
	float wx1 = 0.0; float wz1 = 0.0; float wy1 = 0.0;
	apply_wake(sx, u_pulse0, wx0, wz0, wy0);
	apply_wake(sx, u_pulse1, wx1, wz1, wy1);
	push_x += wx0 + wx1;
	push_z += wz0 + wz1;
	lift_y += wy0 + wy1;

	// Smooth camera sightline clearance evaluated per-strand so close passes never kink.
	vec3 seg = u_ball_local - u_cam_local;
	float seg_len2 = max(dot(seg, seg), 0.001);
	vec3 rel = w_mid - u_cam_local;
	float t_seg = clamp(dot(rel, seg) / seg_len2, 0.0, 1.0);
	vec3 nearest = u_cam_local + seg * t_seg;
	float d_line = abs(w_mid.x - nearest.x);
	float d_cam = length(vec2(sx - u_cam_local.x, u_cam_local.z));
	float near_cam = 1.0 - smoothstep(0.65, 2.6, d_cam);
	float near_line = (1.0 - smoothstep(0.55, 1.9, d_line)) * step(0.05, t_seg) * step(t_seg, 0.98) * (1.0 - smoothstep(0.9, 3.2, abs(nearest.z)));
	float clear_amt = max(near_cam, near_line);
	float clear_dir = (sx >= nearest.x) ? 1.0 : -1.0;
	push_x += clear_dir * clear_amt * 1.65;

	float ox = (wind_x + push_x) * hang;
	float oz = (wind_z + push_z) * hang;
	p.x += ox;
	p.z += oz;
	// Arc upward on fast throws while preserving cord-like silhouette.
	float lateral = length(vec2(ox, oz));
	float cord_lift = min(lateral * lateral * 0.14 / slen, slen * 0.28) * frac;
	p.y += max(cord_lift, lift_y * hang);

	// When a post breaks, the crossbar swings completely outside x = -6..6 and lies flat beside
	// the road; threads keep their round tube radius (no collapse!) and drape over the bar edge.
	if (u_fall > 0.001) {
		float f = u_fall * u_fall * (3.0 - 2.0 * u_fall);
		float u_bar = clamp((sx + 4.4) / 8.8, 0.0, 1.0);
		// Subtract instance translation sx so Godot's model transform roots cords along u_fall_bar_x.
		float fall_x = (u_fall_bar_x - sx) + sin(phase * 2.3) * 0.04;
		float fall_z = u_fall_bar_z + (u_bar - 0.5) * 8.8 * u_fall_dir;
		float loose = smoothstep(0.08, 0.35, frac);
		float drape_out = u_fall_side * (-0.08 + frac * slen * 0.44);
		// Emerge cleanly across the top of the 0.34 m fallen crossbar, then spill limp onto the deck.
		float over_bar = smoothstep(0.08, 0.24, frac);
		float drape_h = mix(0.38, 0.11, over_bar) + 0.015 * sin(phase);
		float drape_y = -(6.0 - 0.34 * 0.45) + drape_h;
		vec3 fall_pos = vec3(
			fall_x + drape_out + sin(phase * 3.1 + frac * 4.0) * 0.10 * loose,
			drape_y + VERTEX.x * 1.15,
			fall_z + cos(phase * 2.7 + frac * 3.0) * 0.12 * loose + VERTEX.z * 1.15
		);
		p = mix(p, fall_pos, f);
		// Rotate cylinder normal horizontally so sunlight lights the top of the draped hemp cords.
		vec3 fall_n = normalize(vec3(0.0, VERTEX.x, VERTEX.z) + vec3(0.0, 0.0001, 0.0));
		NORMAL = normalize(mix(NORMAL, fall_n, f));
	}

	VERTEX = p;
	v_hang = frac;
	v_fiber = sx * 9.7 + phase;
}

void fragment() {
	// Fine helical twist along pale undyed hemp twine (reads rounded and fibrous up close).
	float ply = 0.90 + 0.10 * sin(v_hang * 115.0 + v_fiber * 3.0);
	float wear = mix(1.03, 0.84, smoothstep(0.55, 1.0, v_hang));
	vec3 base = mix(u_hemp_tint, COLOR.rgb, 0.55);
	ALBEDO = base * ply * wear;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
	SPECULAR = 0.06;
}
