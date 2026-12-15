shader_type spatial;
render_mode cull_back, unshaded, depth_draw_never, fog_disabled;

#include "res://assets/shaders/roll_seam.gdshaderinc"

uniform vec4 enamel : source_color = vec4(0.22, 0.98, 0.83, 1.0);
uniform vec4 pilot_ink : source_color = vec4(1.0);
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform int stamp = -1;
instance uniform float strength;
instance uniform vec4 airflow; // Slipstream, travel phase, compression, drift.
instance uniform vec3 pressure_axis = vec3(0.0, 1.0, 0.0);
varying vec4 shoulder_data;
instance uniform vec4 fittings;
varying vec4 panel_data;
varying float light_scale;
varying flat vec3 hub;

void vertex() {
	// The shell is smooth. Interpolate its light and enamel across the triangles
	// and keep only the crisp trim edges and rivet masks in the fragment pass.
	vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	hub = MODELVIEW_MATRIX[3].xyz;
	vec3 n = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	float sun = dot(n, normalize(vec3(-0.67, 0.86, 0.30)));
	light_scale = 0.76 + 0.25 * n.y + max(0.0, sun) * 0.15;
	float angle = atan(VERTEX.z, VERTEX.x + VERTEX.y);
	float load = -dot(n, mat3(VIEW_MATRIX) * pressure_axis);
	float flow = n.y - n.z * 0.34 + n.x * 0.18;
	shoulder_data = vec4(sin(2.0 * angle), load, flow, abs(n.x));
	float rivets = sin((4.0 + fittings.y) * angle);
	panel_data = vec4(dot(n, normalize(-view_pos.xyz)), sun, roll_seam(VERTEX), rivets);
	// Sit just proud of the fasteners at the edge of the opening.
	view_pos.z += 0.095;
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
	float shoulder = 1.0 - smoothstep(0.40, 0.69, facing);
	// Continue the front panel across the exposed lining. Only the far wall
	// receives it, so the pilot, seat and hardware cut a clean silhouette.
	float lining = 0.0;
	if (facing > 0.40) {
		float depth = texture(scene_depth, SCREEN_UV).r;
		vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		vec3 offset = hit.xyz / max(0.00001, hit.w) - hub;
		float r2 = dot(offset, offset);
		lining = smoothstep(0.18, 0.39, dot(offset, normalize(hub)))
			* smoothstep(0.51, 0.73, r2) * (1.0 - smoothstep(1.04, 1.30, r2));
	}
	float seam = panel_data.z;
	float aa = max(fwidth(seam), 0.012);
	float panel = smoothstep(-aa, aa, seam);
	float band = 0.034 + 0.016 * fittings.x;
	float lip = 1.0 - smoothstep(band - aa, band + aa, abs(seam));
	float trim = 1.0 - smoothstep(0.024 - aa, 0.024 + aa, abs(seam + band + 0.024));
	float cut = 1.0 - smoothstep(0.018 - aa, 0.018 + aa, abs(seam - 0.15));
	float rail = max(lip, trim);

	// The warm half has one broad enamel key. Its two edges traverse the
	// shoulders together, from the contact patch up and over the crown.
	vec3 petrol = vec3(0.008, 0.019, 0.029);
	float key = seam - 0.10 * shoulder_data.x;
	float toe = smoothstep(0.36 - aa, 0.36 + aa, key);
	vec3 shell = mix(vec3(0.98, 0.44, 0.055), vec3(1.0, 0.85, 0.55), toe);
	vec3 paint = mix(petrol, shell, panel);
	paint = mix(paint, enamel.rgb, 1.0 - smoothstep(0.068 - aa, 0.068 + aa, abs(seam + 0.19)));
	paint = mix(paint, petrol, trim);
	vec3 brass = mix(vec3(1.0, 0.77, 0.37), vec3(1.0, 1.0, 0.92), fittings.z);
	paint = mix(paint, mix(brass, vec3(1.0, 0.31, 0.07), fittings.w), lip);
	paint = mix(paint, petrol, cut * 0.92);
	// Rivets cross the rotating rim with the fitted hardware, clear of the pilot.
	if (fittings.y > 0.0 && abs(seam - 0.23) < 0.10) {
		float rivet = length(vec2((seam - 0.23) * 13.0, panel_data.w * 2.7));
		paint = mix(paint, petrol, shoulder * (1.0 - smoothstep(0.83, 1.0, rivet)));
		paint = mix(paint, brass, shoulder * (1.0 - smoothstep(0.43, 0.63, rivet)));
	}
	if (stamp >= 0 && abs(seam + 0.36) < 0.21 && shoulder > 0.0) {
		vec2 p = vec2(shoulder_data.x * 2.75, (seam + 0.36) * 5.4);
		float edge = max(die_cut(p), length(p) - 0.98);
		float cutout = 1.0 - smoothstep(-0.13, 0.13, edge);
		paint = mix(paint, mix(pilot_ink.rgb, vec3(1.0), 0.32), shoulder * cutout);
	}
	// The light rides the outside of the cage. Impact loads the downhill
	// shoulder as the existing suspension compresses the entire mount.
	float sweep = shoulder_data.z + 2.75 * airflow.y - 1.28;
	float wind = (1.0 - smoothstep(0.025, 0.16, abs(sweep))) + 0.56 * (1.0 - smoothstep(0.0, 0.07, abs(sweep - 0.25)));
	float glint = wind * airflow.x * smoothstep(0.46, 0.80, shoulder_data.w);
	float pressure = smoothstep(0.36, 0.85, shoulder_data.y) * (airflow.z + 0.40 * airflow.w);
	paint = mix(paint, brass, shoulder * min(0.82, pressure));
	paint = mix(paint, vec3(0.94, 1.0, 1.0), shoulder * glint * 0.86);
	float sun = max(0.0, panel_data.y);
	float fresnel = 1.0 - smoothstep(0.0, 0.36, facing);
	vec3 sky = vec3(0.92, 0.99, 0.95);
	paint *= light_scale;
	paint = mix(paint, sky, fresnel * (0.39 + 0.55 * sun));
	ALBEDO = mix(paint, sky, 0.82 * smoothstep(0.98, 1.0, sun));
	float glaze = mix(0.86, 0.76, panel) + toe * 0.10;
	float rim = shoulder * min(0.96, glaze + fresnel * 0.16 + rail * 0.20);
	float pane = lining * (0.64 + rail * 0.25);
	ALPHA = strength * max(rim, pane);
}
