shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_never, shadows_disabled;
instance uniform vec4 enamel : source_color = vec4(1.0);
instance uniform vec4 focus_ball;
instance uniform vec3 span;
instance uniform vec3 beat;
instance uniform vec3 impact;
instance uniform float burst_scale = 1.0;
varying flat vec3 ball_view;
varying float fade;
varying float band;
varying float shine;

void vertex() {
	ball_view = (VIEW_MATRIX * vec4(focus_ball.xyz, 1.0)).xyz;
	vec3 path = mat3(VIEW_MATRIX) * span;
	vec3 origin = MODELVIEW_MATRIX[3].xyz;
	float lift = clamp(length(path) * 0.34, 1.95, 3.6);
	float flight = beat.x;
	float hit = beat.y;
	float part = VERTEX.z;
	vec2 profile = VERTEX.xy;
	band = UV.y;
	shine = UV.x;
	fade = beat.z;
	if ((part < 1.5 && hit >= 0.70) || (part >= 1.5 && flight < 1.0)) {
		VERTEX = origin;
	} else if (part < 1.5) {
		float travel = part < 0.5 ? profile.x : flight;
		vec2 tangent = path.xy + vec2(0.0, 4.0 * lift * (1.0 - 2.0 * travel));
		vec2 axis = length(tangent) > 0.001 ? normalize(tangent) : vec2(1.0, 0.0);
		vec2 side = vec2(-axis.y, axis.x);
		VERTEX = origin + path * travel;
		VERTEX.y += 4.0 * lift * travel * (1.0 - travel);
		if (part < 0.5) {
			float wake = flight - travel + hit * 0.92;
			fade *= step(0.001, dot(span, span));
			float kink = sin(travel * TAU * 3.0) * sin(travel * PI) * 0.15;
			VERTEX.xy += side * (profile.y * 0.21 + kink);
			fade *= (1.0 - smoothstep(0.06, 0.72, wake)) * step(0.0, wake);
			band = profile.y;
		} else {
			VERTEX.xy += mat2(axis, side) * (profile - vec2(0.58, 0.03)) * 1.45;
			fade *= 1.0 - step(1.0, flight);
		}
	} else if (part < 5.5) {
		float angle = (part - 2.0) * PI * 0.5 + 0.58;
		vec2 axis = vec2(cos(angle), sin(angle));
		vec2 side = vec2(-axis.y, axis.x);
		VERTEX = origin + path;
		VERTEX -= normalize(VERTEX) * 0.85;
		float release = smoothstep(0.08, 0.62, hit);
		VERTEX.xy += axis * (0.36 + release * 1.15 + profile.x * (1.35 - release)) + side * profile.y * 1.0;
		fade *= step(1.0, flight) * smoothstep(0.06, 0.25, hit) * (1.0 - smoothstep(0.54, 1.0, hit));
	} else {
		VERTEX = origin + path;
		VERTEX -= normalize(VERTEX) * 0.72;
		if (part < 6.5) {
			VERTEX.xy += profile * (0.32 + 0.61 * impact.x);
			fade *= impact.x;
			band = UV.y * 0.22;
		} else {
			float angle = (part - 7.0 + profile.x * (0.96 - 0.42 * impact.y)) * TAU / 10.0;
			float radius = 0.48 + impact.z * impact.y + profile.y * (0.19 - 0.12 * impact.y);
			VERTEX.xy += vec2(cos(angle), sin(angle)) * radius;
			fade *= smoothstep(0.0, 0.18, impact.y) * (1.0 - smoothstep(0.68, 1.0, hit));
		}
	}
	VERTEX = origin + (VERTEX - origin) * burst_scale;
}

void fragment() {
	vec3 offset = ball_view - VIEW * dot(ball_view, VIEW);
	float clear = smoothstep(1.36, 2.25, dot(offset, offset) / (focus_ball.w * focus_ball.w));
	float edge = abs(band);
	float white = shine * (1.0 - smoothstep(0.08, 0.30, edge));
	float pulse = 0.78 + 0.22 * smoothstep(0.0, 0.25, shine);
	vec3 metal = mix(enamel.rgb * 1.72 * pulse, vec3(2.15, 2.25, 2.10), white);
	ALBEDO = mix(metal, vec3(0.015, 0.028, 0.082), smoothstep(0.66, 0.84, edge));
	ALPHA = clear * fade * smoothstep(1.2, 3.4, -VERTEX.z) * (1.0 - smoothstep(0.86, 1.0, edge));
}
