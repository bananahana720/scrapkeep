shader_type spatial;
render_mode cull_back, unshaded, depth_draw_never, fog_disabled;

#include "res://assets/shaders/roll_seam.gdshaderinc"

uniform vec4 enamel : source_color = vec4(0.22, 0.98, 0.83, 1.0);
instance uniform float strength;
instance uniform vec4 fittings;
varying vec4 panel_data;
varying float light_scale;

void vertex() {
	// The shell is smooth. Interpolate its light and enamel across the triangles
	// and keep only the crisp trim edges and rivet masks in the fragment pass.
	vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	float sun = dot(n, normalize(vec3(-0.67, 0.86, 0.30)));
	light_scale = 0.76 + 0.25 * n.y + max(0.0, sun) * 0.15;
	float angle = atan(VERTEX.z, VERTEX.x + VERTEX.y);
	float rivets = sin((4.0 + fittings.y) * angle);
	panel_data = vec4(dot(n, normalize(-view_pos.xyz)), sun, roll_seam(VERTEX), rivets);
	// Sit just proud of the fasteners at the edge of the opening.
	view_pos.z += 0.095;
	POSITION = PROJECTION_MATRIX * view_pos;
}

void fragment() {
	float facing = clamp(panel_data.x, 0.0, 1.0);
	float shoulder = 1.0 - smoothstep(0.39, 0.80, facing);
	float seam = panel_data.z;
	float aa = max(fwidth(seam), 0.012);
	float panel = smoothstep(-aa, aa, seam);
	float band = 0.047 + 0.022 * fittings.x;
	float lip = 1.0 - smoothstep(band - aa, band + aa, abs(seam));
	float trim = 1.0 - smoothstep(0.024 - aa, 0.024 + aa, abs(seam + band + 0.024));
	float cut = 1.0 - smoothstep(0.018 - aa, 0.018 + aa, abs(seam - 0.15));
	float rail = max(lip, trim);

	// Keep most of the colour at the shoulder so the pilot reads through the centre.
	vec3 petrol = vec3(0.008, 0.019, 0.029);
	vec3 paint = mix(petrol, enamel.rgb, panel);
	paint = mix(paint, petrol, trim);
	vec3 brass = mix(vec3(1.0, 0.77, 0.37), vec3(1.0, 1.0, 0.92), fittings.z);
	paint = mix(paint, mix(brass, vec3(1.0, 0.31, 0.07), fittings.w), lip);
	paint = mix(paint, petrol, cut * 0.92);
	paint = mix(paint, enamel.rgb * 0.44, (1.0 - shoulder) * (1.0 - rail) * panel);
	// Rivets cross the rotating rim with the fitted hardware, clear of the pilot.
	if (fittings.y > 0.0 && abs(seam - 0.23) < 0.10) {
		float rivet = length(vec2((seam - 0.23) * 13.0, panel_data.w * 2.7));
		paint = mix(paint, petrol, shoulder * (1.0 - smoothstep(0.83, 1.0, rivet)));
		paint = mix(paint, brass, shoulder * (1.0 - smoothstep(0.43, 0.63, rivet)));
	}
	float sun = max(0.0, panel_data.y);
	float fresnel = 1.0 - smoothstep(0.0, 0.36, facing);
	vec3 sky = vec3(0.92, 0.99, 0.95);
	paint *= light_scale;
	paint = mix(paint, sky, fresnel * (0.39 + 0.55 * sun));
	ALBEDO = mix(paint, sky, 0.82 * smoothstep(0.98, 1.0, sun));
	float glaze = mix(0.08, 0.92, shoulder);
	ALPHA = strength * min(0.96, glaze + fresnel * 0.20 + rail * mix(0.31, 0.13, shoulder));
}
