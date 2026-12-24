shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform;

uniform float distance_flown;
uniform float airspeed;
uniform float strength;

varying vec3 tint;
varying float opacity;

void vertex() {
	// Stream a hollow sleeve of filaments and windblown chaff past the rider.
	// Its axis follows the actual arc. Keep the streaks broadside to the eye.
	vec4 seed = INSTANCE_CUSTOM;
	float phase = fract(seed.x + distance_flown * mix(0.069, 0.093, seed.y));
	float angle = seed.z * TAU + 0.16 * phase;
	float radius = mix(1.35, 4.55, seed.w);
	vec3 local = vec3(vec2(cos(angle), sin(angle)) * radius, 6.0 - 11.0 * phase);
	vec3 center = (MODELVIEW_MATRIX * vec4(local, 1.0)).xyz;
	vec3 axis = MODELVIEW_MATRIX[2].xyz;
	vec3 across = normalize(cross(center, axis) + vec3(0.0001, 0.0, 0.0));
	float fade = smoothstep(0.0, 0.22, phase) * (1.0 - smoothstep(0.72, 1.0, phase));
	if (INSTANCE_ID % 3 == 0) {
		float stretch = mix(0.66, 2.05, smoothstep(10.0, 29.0, airspeed));
		VERTEX = center + axis * VERTEX.y * mix(1.2, 3.4, seed.y) * stretch + across * VERTEX.x * 0.061;
		tint = vec3(1.47, 1.88, 2.0);
		opacity = strength * fade * 0.58;
	} else {
		float spin = angle + phase * 8.0;
		vec2 dir = vec2(cos(spin), sin(spin));
		vec2 fleck = dir * VERTEX.x * 0.15 + vec2(-dir.y, dir.x) * VERTEX.y * 0.081;
		VERTEX = center + vec3(fleck, 0.0);
		tint = mix(vec3(0.64, 0.22, 0.023), vec3(1.94, 1.71, 0.57), seed.y);
		// A fleck a metre from the eye would look like a loose sheet as big as a sail.
		opacity = strength * fade * 0.95 * smoothstep(2.0, 5.0, length(center));
	}
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	ALBEDO = tint;
	ALPHA = opacity * (1.0 - smoothstep(0.32, 1.0, p.x + p.y * p.y));
}
