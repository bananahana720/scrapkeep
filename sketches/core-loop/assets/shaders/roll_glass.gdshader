shader_type spatial;
render_mode cull_back, unshaded, depth_draw_never, fog_disabled;

#include "res://assets/shaders/roll_seam.gdshaderinc"

uniform vec4 enamel : source_color = vec4(0.22, 0.98, 0.83, 1.0);
uniform vec4 pilot_ink : source_color = vec4(1.0);
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform int stamp = -1;
// How much of the rolling paint also covers the far wall behind the pilot. The rim always has all of it.
uniform float far_paint : hint_range(0.0, 1.0) = 1.0;
// 1 on a hand-built ball: the plain skin carries roll_paint, and this coat draws the same.
uniform float marked = 0.0;
// The pilot's own colour for the pale stripe. At alpha 0 the stripe takes the colour of the ground, as on every other ball.
uniform vec4 stripe : source_color = vec4(0.0);
// The paint the player chose, in place of the orange. Alpha 0 is none.
uniform vec4 worn_paint : source_color = vec4(0.0);
// An earned shell's fittings stand over the coat: it then lies on the plating instead of in front of it.
uniform bool under_fittings = false;
instance uniform float strength;
instance uniform vec4 airflow; // Slipstream, travel phase, compression, drift.
instance uniform vec3 pressure_axis = vec3(0.0, 1.0, 0.0);
varying vec4 shoulder_data;
instance uniform vec4 fittings;
varying vec4 panel_data;
varying vec3 shell_pos;
varying float light_scale;
varying flat vec3 hub;

void vertex() {
	// Interpolate shell coordinates cleanly so stripes, chevrons and rivets stay
	// razor-sharp across every triangle as the ball rolls over the crown.
	vec4 view_pos = MODELVIEW_MATRIX * vec4(under_fittings ? VERTEX * 0.985 : VERTEX, 1.0);
	hub = MODELVIEW_MATRIX[3].xyz;
	shell_pos = VERTEX;
	vec3 n = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	float sun = dot(n, normalize(vec3(-0.67, 0.86, 0.30)));
	light_scale = 0.72 + 0.24 * n.y + max(0.0, sun) * 0.22;
	float load = -dot(n, mat3(VIEW_MATRIX) * pressure_axis);
	float flow = n.y - n.z * 0.34 + n.x * 0.18;
	shoulder_data = vec4(0.0, load, flow, abs(n.x));
	panel_data = vec4(dot(n, normalize(-view_pos.xyz)), sun, 0.0, 0.0);
	// Sit proud of the cutaway rim fasteners so depth never z-fights or flickers.
	view_pos.z += under_fittings ? 0.0 : 0.075;
	POSITION = PROJECTION_MATRIX * view_pos;
}

// Die cuts in the dark half use the same shape as the pilot's field marks.
float die_cut(vec2 p) {
	vec2 q = abs(p);
	if (stamp == 0) { return abs(length(p) - 0.67) - 0.24; }
	if (stamp == 1) { return abs(p.y + 0.36 - q.x * 0.85) - 0.30; }
	if (stamp == 2) { return min(q.x, q.y) * 1.85 + max(q.x, q.y) - 0.96; }
	if (stamp == 3) { return abs(q.x - q.y) - 0.32; }
	if (stamp == 4) { return abs(max(q.x, q.y) - 0.61) - 0.23; }
	if (stamp == 5) { return abs(q.x - 0.44) - 0.23; }
	return abs(p.y - sin(p.x * 3.1) * 0.42) - 0.28;
}

void fragment() {
	float facing = clamp(panel_data.x, 0.0, 1.0);
	// Wider outer shell band so rolling panels clearly climb from dirt contact over the crown.
	float shoulder = 1.0 - smoothstep(0.45, 0.74, facing);
	// Continue the front panel across the exposed lining. Only the far wall
	// receives it, so the pilot, seat and hardware cut a clean silhouette.
	float lining = 0.0;
	if (facing > 0.42) {
		float depth = texture(scene_depth, SCREEN_UV).r;
		vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		vec3 offset = hit.xyz / max(0.00001, hit.w) - hub;
		float r2 = dot(offset, offset);
		lining = smoothstep(0.16, 0.38, dot(offset, normalize(hub)))
			* smoothstep(0.49, 0.71, r2) * (1.0 - smoothstep(1.04, 1.30, r2));
	}
	vec3 sn = normalize(shell_pos);
	float seam = roll_seam(sn);
	// Orthonormal basis tied to the rolling seam so bands & rivets never warp or drift.
	vec3 axis = normalize(vec3(-0.32, 0.92, -0.22));
	vec3 tangent_a = normalize(cross(axis, vec3(0.0, 0.0, 1.0)));
	vec3 tangent_b = cross(axis, tangent_a);
	float u_ang = atan(dot(sn, tangent_b), dot(sn, tangent_a));
	float stripe_wave = sin(2.0 * u_ang);
	float aa = max(fwidth(seam), 0.012);
	float ang_aa = max(fwidth(stripe_wave), 0.024);
	float panel = smoothstep(-aa, aa, seam);
	float band = 0.044 + 0.018 * fittings.x;
	float lip = 1.0 - smoothstep(band - aa, band + aa, abs(seam));
	float trim = 1.0 - smoothstep(0.026 - aa, 0.026 + aa, abs(seam + band + 0.026));
	float cut = 1.0 - smoothstep(0.020 - aa, 0.020 + aa, abs(seam - 0.16));
	float rail = max(lip, trim);

	// Heavy high-contrast industrial shell: obsidian-petrol gores directly opposite
	// saturated cream-brass and burnt-oxide panels so spin cadence & weight hit hard.
	vec3 petrol = vec3(0.006, 0.014, 0.024);
	vec3 oxide = mix(vec3(0.98, 0.36, 0.04), worn_paint.rgb, worn_paint.a);
	vec3 night = roll_night(petrol, worn_paint);
	vec3 cream = vec3(1.0, 0.88, 0.56);
	float meridian = 1.0 - smoothstep(0.22 - ang_aa, 0.22 + ang_aa, abs(stripe_wave));
	float meridian_edge = 1.0 - smoothstep(0.30 - ang_aa, 0.30 + ang_aa, abs(stripe_wave));
	float crown_belt = 1.0 - smoothstep(0.11 - aa, 0.11 + aa, abs(seam - 0.44));
	vec3 warm_half = mix(oxide, night, meridian * 0.96);
	warm_half = mix(warm_half, cream, max(0.0, meridian_edge - meridian) * 0.96);
	warm_half = mix(warm_half, cream, crown_belt * 0.96);
	vec3 dark_half = mix(night, oxide, meridian * 0.92);
	dark_half = mix(dark_half, cream, max(0.0, meridian_edge - meridian) * 0.88);
	vec3 paint = mix(dark_half, warm_half, panel);
	paint = mix(paint, enamel.rgb, 1.0 - smoothstep(0.056 - aa, 0.056 + aa, abs(seam + 0.21)));
	paint = mix(paint, petrol * 0.45, trim);
	vec3 brass = mix(vec3(1.0, 0.78, 0.34), vec3(1.0, 1.0, 0.92), fittings.z);
	paint = mix(paint, mix(brass, vec3(1.0, 0.31, 0.07), fittings.w), lip);
	paint = mix(paint, petrol * 0.45, cut * 0.92);
	// Crisp rivets along the rotating collar, evenly spaced around the seam normal.
	if (fittings.y > 0.0 && abs(seam - 0.25) < 0.09) {
		float rivet = length(vec2((seam - 0.25) * 14.0, sin((6.0 + fittings.y) * u_ang) * 2.5));
		paint = mix(paint, petrol * 0.4, shoulder * (1.0 - smoothstep(0.83, 1.0, rivet)));
		paint = mix(paint, brass, shoulder * (1.0 - smoothstep(0.43, 0.63, rivet)));
	}
	if (stamp >= 0 && abs(seam + 0.36) < 0.21 && shoulder > 0.0) {
		vec2 p = vec2(stripe_wave * 2.45, (seam + 0.36) * 5.4);
		float edge = max(die_cut(p), length(p) - 0.98);
		float cutout = 1.0 - smoothstep(-0.13, 0.13, edge);
		paint = mix(paint, mix(pilot_ink.rgb, vec3(1.0), 0.28), shoulder * cutout);
	}
	if (marked > 0.0) {
		paint = mix(paint, roll_paint(sn, mix(enamel.rgb, stripe.rgb, stripe.a), worn_paint), marked);
		paint = mix(paint, brass, lip * marked);
	}
	// Slipstream glint & landing-load brass accent ride the shell shoulders.
	float sweep = shoulder_data.z + 2.75 * airflow.y - 1.28;
	float wind = (1.0 - smoothstep(0.025, 0.16, abs(sweep))) + 0.56 * (1.0 - smoothstep(0.0, 0.07, abs(sweep - 0.25)));
	float glint = wind * airflow.x * smoothstep(0.46, 0.80, shoulder_data.w);
	float speed_glow = smoothstep(0.25, 1.0, fittings.z) * max(lip, crown_belt * 0.6);
	float pressure = smoothstep(0.36, 0.85, shoulder_data.y) * (airflow.z + 0.40 * airflow.w);
	paint = mix(paint, brass, shoulder * min(0.80, pressure + speed_glow * 0.45));
	paint = mix(paint, vec3(0.94, 1.0, 1.0), shoulder * min(0.92, glint * 0.78 + speed_glow * 0.32));
	float sun = max(0.0, panel_data.y);
	// Keep the Fresnel sky kiss tight so bold orange/petrol contrast holds all the way to the rim.
	float fresnel = pow(1.0 - smoothstep(0.0, 0.34, facing), 1.5);
	vec3 sky = vec3(0.90, 0.97, 0.96);
	paint *= light_scale;
	paint = mix(paint, sky, fresnel * (0.20 + 0.28 * sun) * (1.0 - 0.65 * marked));
	ALBEDO = mix(paint, sky, 0.70 * smoothstep(0.96, 1.0, sun));
	float glaze = mix(0.96, 0.94, panel) + max(meridian, crown_belt) * 0.04;
	float rim = shoulder * min(0.99, glaze + fresnel * 0.08 + rail * 0.12);
	float pane = far_paint * lining * (0.82 + rail * 0.16);
	ALPHA = strength * max(rim, pane);
}
