shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D wear : source_color, repeat_enable;
uniform vec4 stroke; // wind-up, impact, open, broken plates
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
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.0);
	vec3 metal = COLOR.rgb * (0.50 + 0.78 * patina);
	vec3 furnace = mix(vec3(1.0, 0.33, 0.045), vec3(1.0, 0.038, 0.012), stroke.x);
	furnace = mix(furnace, vec3(0.23, 1.0, 0.58), stroke.z);
	float window = 0.12 + 0.15 * stroke.x + 0.59 * stroke.z;
	float aperture = 1.0 - smoothstep(window, window + 0.045, abs(shutter));
	metal = mix(metal, vec3(0.02, 0.035, 0.04), glass);
	ALBEDO = metal;
	METALLIC = 0.35;
	ROUGHNESS = 0.44 + 0.21 * patina;
	EMISSION = mix(vec3(1.0, 0.66, 0.15), vec3(0.58, 1.0, 0.22), stroke.z)
		* glass * aperture * (3.2 + 3.0 * stroke.x + 3.5 * stroke.y) + metal * 0.12 + vec3(0.08, 0.14, 0.15) * rim
		+ furnace * (vent * (1.6 + stroke.x * 2.2 + stroke.y * 3.0 + 0.3 * stroke.w) + rim * stroke.y * 0.24);
}
