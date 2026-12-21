shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D wear : source_color, repeat_enable;
uniform vec4 stroke; // wind-up, impact, open, broken plates
uniform float magma;
uniform vec3 ball_at;
varying float vent;
varying float glass;
varying float shutter;
varying vec3 ball_view;
varying float clearance;

void vertex() {
	shutter = VERTEX.y;
	vent = 1.0 - step(0.25, COLOR.a);
	glass = 1.0 - step(0.22, abs(COLOR.a - 0.5));
	ball_view = (VIEW_MATRIX * vec4(ball_at, 1.0)).xyz;
	float joint_depth = -(MODELVIEW_MATRIX * vec4(UV2, 0.0, 1.0)).z;
	clearance = smoothstep(7.65, 8.9, joint_depth);
}

void fragment() {
	float near_fade = clearance * smoothstep(4.55, 5.55, -VERTEX.z);
	// Clear only the foreground jaw along the sightline to the rolling ball.
	if (ball_view.z < -0.1 && VERTEX.z > ball_view.z) {
		vec2 offset = VERTEX.xy * (ball_view.z / min(-0.1, VERTEX.z)) - ball_view.xy;
		near_fade *= smoothstep(1.72, 2.85, length(offset));
	}
	if (near_fade <= fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.00584))))) {
		discard;
	}
	float patina = texture(wear, UV).r;
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.2);
	vec3 metal = COLOR.rgb * (0.50 + 0.78 * patina);
	vec3 furnace = mix(vec3(1.0, 0.36, 0.06), vec3(0.28, 0.88, 1.0), stroke.x * 0.72);
	furnace = mix(furnace, vec3(1.0, 0.56, 0.12), stroke.y);
	furnace = mix(furnace, vec3(0.23, 1.0, 0.58), stroke.z);
	float window = 0.12 + 0.38 * step(0.1, magma) + 0.15 * stroke.x + 0.59 * stroke.z;
	float aperture = 1.0 - smoothstep(window, window + 0.045, abs(shutter));
	metal = mix(metal, vec3(0.02, 0.035, 0.04), glass);
	ALBEDO = metal;
	METALLIC = 0.38;
	ROUGHNESS = 0.42 + 0.21 * patina;
	vec3 rim_tint = mix(vec3(0.45, 0.26, 0.09), vec3(0.32, 0.86, 1.0), stroke.x * 0.65);
	rim_tint = mix(rim_tint, vec3(1.0, 0.58, 0.18), stroke.y * 0.9);
	EMISSION = mix(vec3(1.0, 0.72, 0.22), vec3(0.58, 1.0, 0.22), stroke.z)
		* glass * aperture * (3.4 + 3.4 * stroke.x + 4.2 * stroke.y) + metal * 0.32 + rim_tint * rim * (0.95 + stroke.x * 1.15 + stroke.y * 1.6)
		+ furnace * (vent * (1.8 + stroke.x * 2.8 + stroke.y * 3.8 + 0.3 * stroke.w));
	if (magma > 0.0) {
		vec3 molten = mix(vec3(1.0, 0.052, 0.008), vec3(1.0, 0.68, 0.12), smoothstep(0.22, 0.68, patina));
		float core = max(vent, glass * aperture);
		EMISSION = mix(EMISSION, molten * magma, core * (1.0 - stroke.z));
	}
}
